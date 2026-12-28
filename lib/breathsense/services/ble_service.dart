import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/breath_data.dart';
import '../models/heart_data.dart';
import '../models/scores.dart';
import '../models/session_record.dart';
import 'pretend_headset.dart';
import 'session_recorder.dart';
import '../models/settings.dart';

/// Nordic UART Service UUIDs
final Guid uartServiceUuid = Guid("6e400001-b5a3-f393-e0a9-e50e24dcca9e");
final Guid rxCharUuid = Guid("6e400003-b5a3-f393-e0a9-e50e24dcca9e");
final Guid txCharUuid = Guid("6e400002-b5a3-f393-e0a9-e50e24dcca9e");

/// Known device name patterns for the breathing headset
/// (Inner Lands: only the glasses themselves. BreathSense's older bench names, 'sonar' or 'raspberrypi', could be
/// anyone's device in a home)
const List<String> knownDeviceNames = ['glassessense', 'breathsense'];

/// Connection state
enum BleConnectionState {
  bluetoothOff,
  disconnected,
  scanning,
  connecting,
  connected,
}

/// BLE Service for communicating with the breathing headset
class BleService extends ChangeNotifier {
  BleConnectionState _connectionState = BleConnectionState.disconnected;
  BluetoothDevice? _connectedDevice;
  BluetoothDevice? _recentConnectedDevice;
  BluetoothCharacteristic? _txChar;
  
  StreamSubscription? _rxSubscription;
  StreamSubscription? _connectionSubscription;
  StreamSubscription? _scanSubscription;
  StreamSubscription? _adapterStateSubscription;
  StreamSubscription? _isScanningSubscription;

  String _statusMessage = 'Initializing...';
  BreathingMode _currentMode = BreathingMode.heart;   // Replaced by the headset's M report
  bool _modeKnown = false;
  bool _ledEnabled = true;

  // Nudge's settings, from "V,{hold s},{breath alert}" (on connect, on Q and after a change). The per-mode LED levels
  // were removed on 15 Nov 2026 (user: always the full display).
  // Breath-hold warning: no breath this long (s); set with "S,H,{seconds}"
  static const double holdMin = 3, holdMax = 20, holdDefault = 6;
  double _holdSeconds = holdDefault;
  bool _holdKnown = false;
  // Nudge breath alert zone: breath changes prompt only at or below this depth band (0 red, 1 white, 2 light blue,
  // 3 purple); set with "S,A,{band}"
  static const int breathAlertMax = 3;
  int _breathAlert = 0;
  bool _breathAlertKnown = false;
  bool _levelsKnown = false;
  bool _isBleConnected = false;
  bool _isConnecting = false;
  bool _bluetoothOn = false;

  // Current settings from firmware
  OpenBreathingSettings _openSettings = OpenBreathingSettings();
  MoodDetectionSettings _moodSettings = MoodDetectionSettings();
  bool _settingsReceived = false;

  // Ring buffer for breath data (for graph)
  static const int bufferSize = 300;
  final List<double> _flowBuffer = List.filled(bufferSize, 0.0);
  final List<int> _phaseBuffer = List.filled(bufferSize, -1);
  final List<int> _depthBuffer = List.filled(bufferSize, 0);
  int _writeIndex = 0;
  int _sampleCount = 0;

  // Ring buffer for heart waveform (Heart mode graph)
  final List<double> _heartBuffer = List.filled(bufferSize, 0.0);
  int _heartWriteIndex = 0;
  int _heartSampleCount = 0;
  int _heartBpm = 0;
  bool _hasPulseSignal = false;
  int _heartBeatCount = 0;
  int _heartStress = 0;
  int _heartHrv = 0;

  // Headset battery, from "P,{mv},{percent},{usb}" lines (every ~10 s)
  bool _hasBatteryReading = false;
  int _batteryMv = 0;
  int _batteryPercent = -1; // -1 = no battery seen (switch off or not fitted)
  bool _batteryOnUsb = false;

  // Scores computed on the headset (K lines); the app only displays them
  double _fuseHeart = 0.6;   // Combined stress weights last sent (see sendFusionWeights)
  double _fuseHr = 0.5;
  Scores _scores = const Scores();
  final List<int> _coherenceHistory = []; // Last ~5 min of coherence scores (one per K), for the trend line
  static const int coherenceHistoryLen = 300;
  bool _isUnworn = false; // Headset not detecting breath
  // When each stream last arrived, and the last completed breath: the home screen greys a graph whose sensor is
  // quiet (since 15 Nov 2026 the headset sends both H and B in every sensing mode)
  DateTime _lastHeartAt = DateTime(2000);
  DateTime _lastBreathAt = DateTime(2000);
  DateTime _lastBreathCycleAt = DateTime(2000);
  static const Duration streamStale = Duration(seconds: 2);
  // Real accepted heartbeats from E lines (firmware from 15 Nov 2026): local time and beat-to-beat interval. The
  // headset's clock is mapped to ours by the smallest delay seen (BLE latency), so beats keep their true spacing
  final List<BeatEvent> _beats = [];
  int _beatEventCount = 0;
  int? _clockOffsetMs;   // Local ms minus headset ms, smallest seen
  static const Duration beatsKept = Duration(minutes: 2);
  static const Duration breathRecent = Duration(seconds: 30);
  
  // The current session, recorded for its report (user, 15 Nov 2026: a report of all heart and breath data so far)
  final SessionRecorder _recorder = SessionRecorder();

  /// Other services (TherapyService) see every line from the headset, and hear when a connection is ready
  final List<void Function(String line)> lineListeners = [];
  final List<void Function()> connectListeners = [];

  /// Send a raw protocol line (newline added)
  Future<void> send(String line) => _sendMessage('$line\n');

  /// Marked periods (THERAPY_PROPOSAL.md 5.1) restart the live recorder at their start and save its report at the end
  void restartRecorder() => _recorder.restart();
  int _lastBreathPhase = 0; // Track last breath phase for cycle detection

  final _breathDataController = StreamController<BreathData>.broadcast();

  BleConnectionState get connectionState => _connectionState;
  String get statusMessage => _statusMessage;
  BreathingMode get currentMode => _currentMode;
  bool get ledEnabled => _ledEnabled;
  double get holdSeconds => _holdSeconds;
  bool get holdKnown => _holdKnown;
  int get breathAlert => _breathAlert;
  bool get breathAlertKnown => _breathAlertKnown;   // False with firmware older than 15 Nov 2026 (no 5th V field)
  bool get levelsKnown => _levelsKnown;
  Stream<BreathData> get breathDataStream => _breathDataController.stream;
  bool get modeKnown => _modeKnown;
  Scores get scores => _scores;
  List<int> get coherenceHistory => List.unmodifiable(_coherenceHistory);
  double get fuseHeart => _fuseHeart;
  double get fuseHr => _fuseHr;
  int get heartBpm => _heartBpm;
  bool get hasPulseSignal => _hasPulseSignal;
  int get heartBeatCount => _heartBeatCount;
  /// Real heartbeats (E lines), oldest first, the last two minutes
  List<BeatEvent> get beats => List.unmodifiable(_beats);
  int get beatEventCount => _beatEventCount;
  /// The headset sends real beats (E) and one arrived lately
  bool get beatEventsLive => _beats.isNotEmpty && DateTime.now().difference(_beats.last.at) < const Duration(seconds: 5);
  /// The latest pulse wave sample (H), roughly -1..1
  double get latestWave => _heartSampleCount == 0 ? 0 : _heartBuffer[(_heartWriteIndex - 1 + bufferSize) % bufferSize];
  /// The pulse sensor has a rhythm and heart data is arriving
  bool get heartActive =>
      _isBleConnected && _hasPulseSignal && DateTime.now().difference(_lastHeartAt) < streamStale;
  /// Breath data is arriving, the headset sees it worn, and a breath was completed recently (a held breath stays
  /// active for a while, so the graph doesn't grey out during the hold it should show)
  bool get breathActive =>
      _isBleConnected &&
      !_isUnworn &&
      DateTime.now().difference(_lastBreathAt) < streamStale &&
      (_scores.noseWorn || DateTime.now().difference(_lastBreathCycleAt) < breathRecent);
  int get heartStress => _heartStress;
  int get heartHrv => _heartHrv;
  bool get hasBatteryReading => _hasBatteryReading;
  int get batteryMv => _batteryMv;
  int get batteryPercent => _batteryPercent;
  bool get batteryOnUsb => _batteryOnUsb;
  bool get isConnected => _isBleConnected;
  bool get isBluetoothOff => _connectionState == BleConnectionState.bluetoothOff;
  int get currentStressScore => _scores.stressScale;   // -5..+5, from the headset's 0-100
  bool get isMoodCalibrating => _scores.calibrating;
  String get stressLabel => _scores.stressLabel;
  bool get isUnworn => _isUnworn;

  // Vitals for the main screen, in any mode: Heart mode's H lines are fresher, K carries them otherwise
  int get liveBpm =>
      _currentMode == BreathingMode.heart && _hasPulseSignal && _heartBpm > 0 ? _heartBpm : _scores.bpm;
  int get liveHrv => _currentMode == BreathingMode.heart && _heartHrv > 0 ? _heartHrv : _scores.hrvMs;
  double get breathRate => _scores.breathRate;
  bool get heartDetected => liveBpm > 0;
  bool get breathDetected => breathRate > 0 && !(_currentMode == BreathingMode.open && _isUnworn);
  /// The session so far, as a report (null before any readings)
  SessionRecord? sessionSnapshot() => _recorder.snapshot();
  bool get hasSessionData => _recorder.hasData;
  Duration get sessionLength => _recorder.length;
  
  OpenBreathingSettings get openSettings => _openSettings;
  MoodDetectionSettings get moodSettings => _moodSettings;
  bool get settingsReceived => _settingsReceived;

  BleService() {
    debugPrint('[BLE] Service created');
    _startBleStateMonitoring();
    _watchLifecycle();
  }

  /// The stand-in glasses (services/pretend_headset.dart): connected at once, no Bluetooth. The emulator and tests.
  PretendHeadset? _pretend;
  @visibleForTesting
  BleService.silent();
  BleService.pretend() {
    final h = _pretend = PretendHeadset(debugLine);
    _bluetoothOn = _isBleConnected = true;
    _connectionReadyTime = DateTime.now();
    _updateConnectionState(BleConnectionState.connected);
    _updateStatus('Connected to headset');
    h.start();
    Timer(const Duration(milliseconds: 500), () async {
      await send('Q');
      for (final l in List.of(connectListeners)) {
        l();
      }
    });
  }

  /// A line as if from the glasses.
  void debugLine(String line) {
    _connectionReadyTime ??= DateTime.now();
    _handleIncomingData(utf8.encode('$line\n'));
  }

  /// Start a new session (after its report is saved)
  void restartSession() {
    _recorder.restart();
    notifyListeners();
  }


  /// Request Bluetooth permissions
  Future<void> _requestBluetoothAuthorization() async {
    if (Platform.isAndroid) {
      debugPrint('[BLE] Requesting Bluetooth authorization...');
      await Permission.location.request();
      await Permission.bluetoothScan.request();
      await Permission.bluetoothConnect.request();
    }
  }

  /// Clear the flow buffer - called on connect to show only live data
  void _clearBuffer() {
    _flowBuffer.fillRange(0, bufferSize, 0.0);
    _phaseBuffer.fillRange(0, bufferSize, -1);
    _depthBuffer.fillRange(0, bufferSize, 0);
    _writeIndex = 0;
    _sampleCount = 0;
    _clearHeartBuffer();
    debugPrint('[BLE] Buffer cleared');
  }

  void _clearHeartBuffer() {
    _heartBuffer.fillRange(0, bufferSize, 0.0);
    _heartWriteIndex = 0;
    _heartSampleCount = 0;
    _heartBpm = 0;
    _hasPulseSignal = false;
    _heartStress = 0;
    _heartHrv = 0;
  }

  /// Latest [count] heart waveform samples, oldest first (zero-padded)
  List<double> getHeartValues(int count) {
    final result = List.filled(count, 0.0);
    final available = _heartSampleCount < bufferSize ? _heartSampleCount : bufferSize;
    final n = available < count ? available : count;
    for (int i = 0; i < n; i++) {
      final idx = (_heartWriteIndex - n + i + bufferSize) % bufferSize;
      result[count - n + i] = _heartBuffer[idx];
    }
    return result;
  }

  List<double> getFlowValues(int count) {
    if (_sampleCount == 0) return List.filled(count, 0.0);

    final result = <double>[];
    final available = _sampleCount < bufferSize ? _sampleCount : bufferSize;
    final start = (_writeIndex - available + bufferSize) % bufferSize;

    for (int i = 0; i < count && i < available; i++) {
      final idx = (start + (available - count + i)) % bufferSize;
      if (available - count + i >= 0) {
        result.add(_flowBuffer[idx]);
      } else {
        result.add(0.0);
      }
    }

    while (result.length < count) {
      result.insert(0, 0.0);
    }

    return result;
  }

  List<int> getPhaseValues(int count) {
    if (_sampleCount == 0) return List.filled(count, -1);

    final result = <int>[];
    final available = _sampleCount < bufferSize ? _sampleCount : bufferSize;
    final start = (_writeIndex - available + bufferSize) % bufferSize;

    for (int i = 0; i < count && i < available; i++) {
      final idx = (start + (available - count + i)) % bufferSize;
      if (available - count + i >= 0) {
        result.add(_phaseBuffer[idx]);
      } else {
        result.add(-1);
      }
    }

    while (result.length < count) {
      result.insert(0, -1);
    }

    return result;
  }

  List<int> getDepthValues(int count) {
    if (_sampleCount == 0) return List.filled(count, 0);

    final result = <int>[];
    final available = _sampleCount < bufferSize ? _sampleCount : bufferSize;
    final start = (_writeIndex - available + bufferSize) % bufferSize;

    for (int i = 0; i < count && i < available; i++) {
      final idx = (start + (available - count + i)) % bufferSize;
      if (available - count + i >= 0) {
        result.add(_depthBuffer[idx]);
      } else {
        result.add(0);
      }
    }

    while (result.length < count) {
      result.insert(0, 0);
    }

    return result;
  }

  void _startBleStateMonitoring() {
    debugPrint('[BLE] Starting BLE state monitoring...');
    _adapterStateSubscription = FlutterBluePlus.adapterState.listen((state) async {
      debugPrint('[BLE] Adapter state changed: $state');
      
      if (state == BluetoothAdapterState.on) {
        _bluetoothOn = true;
        if (_isBleConnected) {
          return; // Already connected
        }
        _updateConnectionState(BleConnectionState.disconnected);
        _updateStatus('Scanning for breath sensor...');
        _startScanning();
      } else if (state == BluetoothAdapterState.off) {
        _bluetoothOn = false;
        _updateConnectionState(BleConnectionState.bluetoothOff);
        _updateStatus('Turn on Bluetooth to connect');
      }
    });
  }

  Future<void> _startScanning() async {
    if (!_bluetoothOn) {
      debugPrint('[BLE] Cannot scan - Bluetooth is off');
      _updateConnectionState(BleConnectionState.bluetoothOff);
      _updateStatus('Turn on Bluetooth to connect');
      return;
    }
    
    if (_connectionState == BleConnectionState.scanning ||
        _connectionState == BleConnectionState.connecting ||
        _connectionState == BleConnectionState.connected) {
      debugPrint('[BLE] Already scanning/connecting/connected, skipping');
      return;
    }

    _updateConnectionState(BleConnectionState.scanning);
    
    _updateStatus('Scanning for breath sensor...');

    debugPrint('[BLE] Starting scan (no service filter - matching by name)');
    
    try {
      // Scan without service filter - CircuitPython may not advertise services properly
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 15),
      );
    } catch (e) {
      debugPrint('[BLE] Scan start error: $e');
      _updateConnectionState(BleConnectionState.disconnected);
      _updateStatus('Scan failed: $e');
      return;
    }

    _scanSubscription?.cancel();
    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      debugPrint('[BLE] Scan results: ${results.length} devices');
      
      for (final result in results) {
        final name = result.device.platformName;
        debugPrint('[BLE] Found: "$name" (${result.device.remoteId})');
        
        if (name.isEmpty) continue;

        // Priority 1: Recent device
        if (_recentConnectedDevice != null && 
            result.device.remoteId == _recentConnectedDevice!.remoteId) {
          debugPrint('[BLE] Reconnecting to recent device');
          _connect(result.device);
          return;
        }

        // Priority 2: the glasses' own name
        final lowerName = name.toLowerCase();
        if (knownDeviceNames.any((pattern) => lowerName.contains(pattern))) {
          debugPrint('[BLE] Matched by name pattern');
          _connect(result.device);
          return;
        }
      }
    });

    _isScanningSubscription?.cancel();
    _isScanningSubscription = FlutterBluePlus.isScanning.listen((isScanning) {
      debugPrint('[BLE] isScanning: $isScanning');
      if (!isScanning && _connectionState == BleConnectionState.scanning) {
        _updateConnectionState(BleConnectionState.disconnected);
        _updateStatus('Glasses not found. Tap to look again.');
        _lookAgainLater();
      }
    });
  }

  // Looking again (Inner Lands: its glasses section appears by itself when the glasses are near). A 15 s scan, then a
  // rest that grows from 10 s to a minute; only while the app is on screen.
  Timer? _again;
  int _misses = 0;
  bool _foreground = true;
  AppLifecycleListener? _lifecycle;

  void _watchLifecycle() {
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        _misses = 0;
        if (!_isBleConnected && !_isConnecting) _startScanning();
      },
      onHide: () {
        _foreground = false;
        _again?.cancel();
        if (_connectionState == BleConnectionState.scanning) FlutterBluePlus.stopScan();
      },
    );
  }

  void _lookAgainLater([Duration? after]) {
    _again?.cancel();
    if (!_foreground || _disposed) return;
    final wait = after ?? Duration(seconds: (10 * (1 << _misses.clamp(0, 3))).clamp(10, 60));
    _misses++;
    _again = Timer(wait, () {
      if (_foreground && !_disposed && !_isBleConnected && !_isConnecting) _startScanning();
    });
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> _connect(BluetoothDevice device) async {
    if (_isConnecting) {
      debugPrint('[BLE] Already connecting, skipping');
      return;
    }
    
    _isConnecting = true;
    _connectedDevice = device;
    
    debugPrint('[BLE] Stopping scan...');
    await FlutterBluePlus.stopScan();
    _scanSubscription?.cancel();
    _isScanningSubscription?.cancel();

    _updateConnectionState(BleConnectionState.connecting);
    _updateStatus('Connecting to ${device.platformName}...');

    try {
      debugPrint('[BLE] Connecting to ${device.platformName}...');
      await device.connect(timeout: const Duration(seconds: 10));
      debugPrint('[BLE] Connected! Setting up...');
      
      _connectionSubscription?.cancel();
      _connectionSubscription = device.connectionState.listen((state) {
        debugPrint('[BLE] Connection state: $state');
        if (state == BluetoothConnectionState.connected) {
          if (!_isBleConnected) {
            _isBleConnected = true;
            _isConnecting = false;
            _recentConnectedDevice = device;
            _misses = 0;
            _clearBuffer(); // Clear old data so graph shows only live data
            _setupDevice(device);
          }
        } else if (state == BluetoothConnectionState.disconnected) {
          _handleDisconnect();
        }
      });
    } catch (e) {
      debugPrint('[BLE] Connection error: $e');
      _isConnecting = false;
      _updateConnectionState(BleConnectionState.disconnected);
      _updateStatus('Connection failed. Tap to retry.');
      
      _lookAgainLater();
    }
  }

  Future<void> _setupDevice(BluetoothDevice device) async {
    try {
      debugPrint('[BLE] Setting up device ${device.platformName}...');
      
      if (Platform.isAndroid) {
        try {
          await device.requestMtu(250);
          debugPrint('[BLE] MTU set to ${device.mtuNow}');
        } catch (e) {
          debugPrint('[BLE] MTU request failed: $e');
        }
      }

      debugPrint('[BLE] Discovering services...');
      final services = await device.discoverServices();
      debugPrint('[BLE] Found ${services.length} services');
      
      for (final service in services) {
        debugPrint('[BLE] Service: ${service.uuid}');
      }
      
      final uartService = services.firstWhere(
        (s) => s.uuid == uartServiceUuid,
        orElse: () => throw Exception('UART service not found'),
      );
      debugPrint('[BLE] Found UART service');

      _txChar = uartService.characteristics.firstWhere(
        (c) => c.uuid == txCharUuid,
        orElse: () => throw Exception('TX characteristic not found'),
      );
      debugPrint('[BLE] Found TX characteristic');

      final rxChar = uartService.characteristics.firstWhere(
        (c) => c.uuid == rxCharUuid,
        orElse: () => throw Exception('RX characteristic not found'),
      );
      debugPrint('[BLE] Found RX characteristic');

      await rxChar.setNotifyValue(true);
      debugPrint('[BLE] Notifications enabled');

      _rxSubscription?.cancel();
      _rxSubscription = rxChar.onValueReceived.listen(_handleIncomingData);

      _updateConnectionState(BleConnectionState.connected);
      _updateStatus('Connected to headset');
      _modeKnown = false;   // The headset reports its mode (M); connecting doesn't change it
      
      // Mark as ready and clear any buffered junk
      _incomingBuffer = '';
      _connectionReadyTime = DateTime.now();
      
      notifyListeners();
      
      // The headset sends R, P and M on connect; ask again in case they were missed
      await Future.delayed(const Duration(milliseconds: 500));
      await _sendMessage('Q\n');
      for (final l in List.of(connectListeners)) {
        l();
      }
      
      debugPrint('[BLE] Setup complete!');
    } catch (e) {
      debugPrint('[BLE] Setup error: $e');
      _updateConnectionState(BleConnectionState.disconnected);
      _updateStatus('Setup failed: $e');
      try {
        await device.disconnect();   // Start afresh (the disconnect looks again)
      } catch (_) {}
    }
  }

  String _incomingBuffer = '';
  DateTime? _connectionReadyTime;

  void _handleIncomingData(List<int> data) {
    if (_connectionReadyTime == null) return;
    


    try {
      _incomingBuffer += utf8.decode(data);
      
      while (_incomingBuffer.contains('\n')) {
        final index = _incomingBuffer.indexOf('\n');
        final line = _incomingBuffer.substring(0, index).trim();
        _incomingBuffer = _incomingBuffer.substring(index + 1);

        if (line.isEmpty) continue;

        if (line.startsWith('H,')) {
          _handleHeartData(HeartData.fromMessage(line));
        } else if (line.startsWith('B,')) {
          _lastBreathAt = DateTime.now();
          // Debug: log occasionally to see what's coming
          if (_sampleCount % 100 == 0) {
            debugPrint('[BLE] Data: $line');
          }
          final breathData = BreathData.fromMessage(line);
          
          // Track unworn state changes
          if (_isUnworn != breathData.isUnworn) {
            _isUnworn = breathData.isUnworn;
            notifyListeners();
          }
          
          // Skip graph data when unworn (don't chart non-breath data)
          if (!breathData.isUnworn) {
            _flowBuffer[_writeIndex] = breathData.flowValue;
            _phaseBuffer[_writeIndex] = breathData.guidedPhase;
            _depthBuffer[_writeIndex] = breathData.depthColor;
            _writeIndex = (_writeIndex + 1) % bufferSize;
            _sampleCount++;
          }
          
          // Track unworn state
          _isUnworn = breathData.isUnworn;
          
          // A completed exhale->inhale is one breath: count it, and snapshot the headset's latest
          // scores for the session report (bookkeeping only; scores come from K lines)
          if (!breathData.isUnworn && breathData.phase == 1 && _lastBreathPhase == 2) {
            _lastBreathCycleAt = DateTime.now();
          }
          _lastBreathPhase = breathData.phase;
          
          _breathDataController.add(breathData);
        } else if (line.startsWith('K,')) {
          final k = Scores.fromMessage(line);
          if (k != null) {
            _scores = k;
            if (_currentMode != BreathingMode.off) _recorder.addScores(k, heartOn: heartDetected, breathOn: breathDetected);
            if (k.coherence >= 0) {
              _coherenceHistory.add(k.coherence);
              if (_coherenceHistory.length > coherenceHistoryLen) _coherenceHistory.removeAt(0);
            }
            notifyListeners();
          }
        } else if (line.startsWith('M,')) {
          _parseModeReport(line);
        } else if (line.startsWith('R,')) {
          _parseSettingsResponse(line);
        } else if (line.startsWith('P,')) {
          _parseBattery(line);
        } else if (line.startsWith('V,')) {
          _parseLevels(line);
        } else if (line.startsWith('E,')) {
          _parseBeat(line);
          _recorder.addBeat();
        } else if (line.startsWith('W,')) {   // A nudge warning: W,{reason 1 held 2 shallow 3 both},...
          final reason = int.tryParse(line.split(',')[1].trim());
          if (reason != null) _recorder.addWarning(reason);
        }
        for (final l in lineListeners) {
          l(line);
        }
      }
    } catch (e) {
      debugPrint('[BLE] Parse error: $e');
      // If decode fails, clear buffer to recover
      _incomingBuffer = '';
    }
  }

  void _handleHeartData(HeartData data) {
    _lastHeartAt = DateTime.now();
    _heartBuffer[_heartWriteIndex] = data.waveValue;
    _heartWriteIndex = (_heartWriteIndex + 1) % bufferSize;
    _heartSampleCount++;

    // Only rebuild listeners when the readout changes (~once per beat), not per sample
    if (data.bpm != _heartBpm ||
        data.hasSignal != _hasPulseSignal ||
        data.beatCount != _heartBeatCount ||
        data.hrvMs != _heartHrv) {
      _heartBpm = data.bpm;
      _hasPulseSignal = data.hasSignal;
      _heartBeatCount = data.beatCount;
      _heartStress = data.stress;
      _heartHrv = data.hrvMs;
      notifyListeners();
    }
  }

  /// The headset's mode report: on connect and on every change (button, app, waking)
  void _parseModeReport(String message) {
    final parts = message.split(',');
    if (parts.length < 2) return;
    final mode = BreathingModeExtension.fromLetter(parts[1].trim());
    if (mode == null) return;
    _applyMode(mode);
  }

  void _applyMode(BreathingMode mode) {
    final previous = _currentMode;
    _currentMode = mode;
    _modeKnown = true;
    if (mode == BreathingMode.off || previous == BreathingMode.off) {
      _lastBreathPhase = 0; // Sensing was paused; don't count a stale cycle
    }
    notifyListeners();
  }

  void _parseBeat(String message) {
    final parts = message.split(',');
    if (parts.length < 3) return;
    final ts = int.tryParse(parts[1].trim());
    final ibi = int.tryParse(parts[2].trim());
    if (ts == null || ibi == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final offset = now - ts;
    // Smallest delay seen; re-learn if the headset restarted (its clock jumped back) or the estimate is far off
    if (_clockOffsetMs == null || offset < _clockOffsetMs! || offset - _clockOffsetMs! > 2000) _clockOffsetMs = offset;
    _beats.add(BeatEvent(DateTime.fromMillisecondsSinceEpoch(ts + _clockOffsetMs!), ibi));
    final cut = DateTime.now().subtract(beatsKept);
    while (_beats.isNotEmpty && _beats.first.at.isBefore(cut)) {
      _beats.removeAt(0);
    }
    _beatEventCount++;
  }

  void _parseLevels(String message) {
    final parts = message.split(',');
    if (parts.length < 3) return;
    final hold = double.tryParse(parts[1].trim());
    if (hold != null) {
      _holdSeconds = hold.clamp(holdMin, holdMax);
      _holdKnown = true;
    }
    final alert = int.tryParse(parts[2].trim());
    if (alert != null) {
      _breathAlert = alert.clamp(0, breathAlertMax);
      _breathAlertKnown = true;
    }
    _levelsKnown = true;
    notifyListeners();
  }

  /// Set the nudge's breath-hold warning time (seconds without a breath). The headset saves it and echoes V.
  Future<void> setHoldSeconds(double seconds) async {
    _holdSeconds = seconds.clamp(holdMin, holdMax);
    notifyListeners();
    await _sendMessage('S,H,${_holdSeconds.toStringAsFixed(0)}\n');
  }

  /// Set the nudge's breath alert zone (0 red only .. 3 up to purple). The headset saves it and echoes V.
  Future<void> setBreathAlert(int band) async {
    _breathAlert = band.clamp(0, breathAlertMax);
    notifyListeners();
    await _sendMessage('S,A,$_breathAlert\n');
  }

  void _parseBattery(String message) {
    final parts = message.split(',');
    if (parts.length < 4) return;
    final mv = int.tryParse(parts[1]);
    final percent = int.tryParse(parts[2]);
    if (mv == null || percent == null) return;
    final onUsb = parts[3] == '1';
    if (_hasBatteryReading && percent == _batteryPercent && onUsb == _batteryOnUsb) {
      _batteryMv = mv;
      return;
    }
    _hasBatteryReading = true;
    _batteryMv = mv;
    _batteryPercent = percent;
    _batteryOnUsb = onUsb;
    notifyListeners();
  }

  void _parseSettingsResponse(String message) {
    try {
      final parts = message.split(',');
      if (parts.length >= 12) {
        _openSettings = OpenBreathingSettings(
          veryShortMax: double.parse(parts[1]),
          shortMax: double.parse(parts[2]),
          mediumMax: double.parse(parts[3]),
          longMax: double.parse(parts[4]),
          sensitivity: int.parse(parts[5]),
        );
        // Parts 6-11 are the old guided settings, kept in place but unused
        // Mood settings (parts 12-15 if present)
        if (parts.length >= 16) {
          _moodSettings = MoodDetectionSettings(
            calmRatio: double.parse(parts[12]),
            calmVariability: double.parse(parts[13]),
            focusConsistency: double.parse(parts[14]),
            calibrationBreaths: int.parse(parts[15]),
          );
        }
        // LED enabled (part 16; part 17 was the guided colour scheme)
        if (parts.length >= 17) {
          _ledEnabled = int.parse(parts[16]) == 1;
        }
        _settingsReceived = true;
        debugPrint('[BLE] Settings received (LED: $_ledEnabled)');
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[BLE] Settings parse error: $e');
    }
  }

  Future<void> requestSettings() async {
    await _sendMessage('Q\n');
  }

  void _handleDisconnect() {
    debugPrint('[BLE] Disconnected');
    _rxSubscription?.cancel();
    _connectionSubscription?.cancel();
    _connectedDevice = null;
    _txChar = null;
    _modeKnown = false;
    _levelsKnown = false;
    _isBleConnected = false;
    _isConnecting = false;
    _connectionReadyTime = null;
    _incomingBuffer = '';
    _hasBatteryReading = false;
    _batteryPercent = -1;
    
    // Show "Calibrating..." until the headset's next scores arrive
    _scores = const Scores();
    _coherenceHistory.clear();
    _beats.clear();
    _clockOffsetMs = null;
    _isUnworn = false;
    
    _updateConnectionState(BleConnectionState.disconnected);
    
    _updateStatus('Disconnected. Looking again...');
    _lookAgainLater(const Duration(seconds: 2));
  }

  Future<void> _sendMessage(String message) async {
    if (_pretend != null) return _pretend!.receive(message);
    if (_txChar == null || !isConnected) {
      debugPrint('[BLE] Cannot send: not connected');
      return;
    }

    try {
      final bytes = utf8.encode(message);
      // Use write WITH response for reliable delivery
      await _txChar!.write(bytes, withoutResponse: false);
      debugPrint('[BLE] Sent: ${message.trim()}');
    } catch (e) {
      debugPrint('[BLE] Send error: $e');
    }
  }

  /// Ask the headset to change mode. It replies with an M report, but show the change straight away.
  Future<void> setMode(BreathingMode mode) async {
    await _sendMessage(mode.toMessage());
    _applyMode(mode);
  }

  Future<void> toggleLed() async {
    _ledEnabled = !_ledEnabled;
    await _sendMessage('L,${_ledEnabled ? 1 : 0}\n');
    notifyListeners();
  }

  Future<void> updateOpenSettings(OpenBreathingSettings newSettings) async {
    _openSettings = newSettings;
    if (_currentMode == BreathingMode.open) {
      await _sendMessage(newSettings.toMessage());
    }
    notifyListeners();
  }

  Future<void> sendSensitivity(int preset) async {
    await _sendMessage('S,C,$preset\n');
  }

  /// Mood tuning, including the stress weights: the headset computes the scores now
  Future<void> sendMoodSettings(MoodDetectionSettings settings) async {
    _moodSettings = settings;
    await _sendMessage(settings.toMessage());
    notifyListeners();
  }

  /// Weights of the combined stress score: the heart's share (breath gets the rest, when the nose
  /// clip is worn), and heart rate's share within the heart part (HRV gets the rest). The headset
  /// saves them; R doesn't report them, so the app shows the last values it sent (defaults 0.6, 0.5).
  /// Show combined-stress weights while a slider is dragged, without sending (send on release)
  void previewFusionWeights({required double heartShare, required double hrShare}) {
    _fuseHeart = heartShare;
    _fuseHr = hrShare;
    notifyListeners();
  }

  Future<void> sendFusionWeights({required double heartShare, required double hrShare}) async {
    _fuseHeart = heartShare;
    _fuseHr = hrShare;
    final h = heartShare.toStringAsFixed(2), b = (1 - heartShare).toStringAsFixed(2);
    final r = hrShare.toStringAsFixed(2), v = (1 - hrShare).toStringAsFixed(2);
    await _sendMessage('S,W,$h,$b,$r,$v\n');
    notifyListeners();
  }

  void startManualScan() {
    debugPrint('[BLE] Manual scan requested');
    _scanSubscription?.cancel();
    _isScanningSubscription?.cancel();
    FlutterBluePlus.stopScan();
    _updateConnectionState(BleConnectionState.disconnected);
    Future.delayed(const Duration(milliseconds: 200), () {
      _startScanning();
    });
  }
  
  /// Open system Bluetooth settings
  Future<void> openBluetoothSettings() async {
    debugPrint('[BLE] Opening Bluetooth settings...');
    try {
      await FlutterBluePlus.turnOn();
    } catch (e) {
      debugPrint('[BLE] Could not open settings: $e');
    }
  }

  void _updateConnectionState(BleConnectionState state) {
    debugPrint('[BLE] State: $state');
    _connectionState = state;
    notifyListeners();
  }

  void _updateStatus(String message) {
    debugPrint('[BLE] Status: $message');
    _statusMessage = message;
    notifyListeners();
  }

  @override
  void dispose() {
    debugPrint('[BLE] Disposing service');
    _disposed = true;
    _again?.cancel();
    _lifecycle?.dispose();
    _pretend?.stop();
    if (_pretend != null) return super.dispose();
    FlutterBluePlus.stopScan();
    _rxSubscription?.cancel();
    _connectionSubscription?.cancel();
    _scanSubscription?.cancel();
    _isScanningSubscription?.cancel();
    _adapterStateSubscription?.cancel();
    _breathDataController.close();
    _connectedDevice?.disconnect();
    super.dispose();
  }
}

/// A real heartbeat from the headset (E line): when it happened (local time) and the interval since the one before
class BeatEvent {
  final DateTime at;
  final int ibiMs;
  const BeatEvent(this.at, this.ibiMs);
  double get bpm => ibiMs > 0 ? 60000.0 / ibiMs : 0;
}
