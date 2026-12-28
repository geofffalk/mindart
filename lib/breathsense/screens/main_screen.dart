import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/settings.dart';
import '../services/ble_service.dart';
import '../services/profiles.dart';
import '../services/therapy_service.dart';
import 'profiles_screen.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/breath_graph.dart';
import '../widgets/heart_monitor.dart';
import '../widgets/session_dialog.dart';
import '../widgets/therapy_controls.dart';
import '../widgets/vitals_panel.dart';
import 'settings_screen.dart';

/// Main screen with breath graph, mode selector, and connection status
class MainScreen extends StatelessWidget {
  /// Back to Inner Lands (this is a page of its own in there).
  final VoidCallback? onLeave;
  const MainScreen({super.key, this.onLeave});

  @override
  Widget build(BuildContext context) {
    // Guided sessions open as a dialog (user, 23 Nov 2026)
    return SessionDialogHost(child: Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        titleSpacing: onLeave == null ? 16 : 0,
        leading: onLeave == null ? null : BackButton(onPressed: onLeave),
        title: const BrandTitle(),
        actions: [
          Consumer<Profiles>(
            // A small initial badge (23 Nov 2026: the name chip overflowed the header on a phone)
            builder: (context, pr, _) => IconButton(
              tooltip: pr.active.name,
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfilesScreen())),
              icon: CircleAvatar(
                radius: 14,
                backgroundColor: AppColors.accent,
                child: Text(pr.active.name.isEmpty ? '?' : pr.active.name.characters.first.toUpperCase(),
                    style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ),
          ),
          _BatteryIndicator(),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          // Calibration is silent (user, 23 Nov 2026): the same screen from the first minute. While a guided session
          // runs: only its card (with STOP) and the heart and breath graphs (user, 23 Nov 2026)
          child: Selector<TherapyService, bool>(
            selector: (_, t) => t.sessionActive,
            builder: (context, session, _) => Column(
            children: [
              const SizedBox(height: 10),
              // Connection status
              _ConnectionStatus(),

              const SizedBox(height: 12),

              // Show Lights toggle - right justified
              if (!session) Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Consumer<BleService>(
                  builder: (context, bleService, _) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          'Show lights on headset',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: bleService.isConnected ? AppColors.text : AppColors.faint,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Switch(
                          value: bleService.ledEnabled,
                          onChanged: bleService.isConnected ? (value) {
                            bleService.toggleLed();
                          } : null,
                        ),
                      ],
                    );
                  },
                ),
              ),

              const SizedBox(height: 8),

              // Unified dark section: Graph + Mood indicators
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A2E),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    // Heart and breath together, whatever the headset's mode; each greys out without a signal
                    const HeartMonitor(height: 160),
                    const SizedBox(height: 10),
                    const BreathGraph(height: 170),
                    
                    const SizedBox(height: 12),
                    
                    // Every live reading, whichever mode the headset is in
                    const VitalsPanel(),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Pause, calm now, marked periods, journey and setup (THERAPY_PROPOSAL.md 5)
              if (!session) const TherapyControls(),

              if (!session) const SizedBox(height: 24),

              // Current mode indicator
              if (!session) _CurrentModeIndicator(),

              const SizedBox(height: 16),
            ],
          ),
          ),
        ),
      ),
    ));
  }
}

/// Headset battery level; hidden until the headset reports one
class _BatteryIndicator extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<BleService>(
      builder: (context, bleService, _) {
        if (!bleService.isConnected || !bleService.hasBatteryReading) {
          return const SizedBox.shrink();
        }
        final percent = bleService.batteryPercent;
        final noBattery = percent < 0;
        final IconData icon;
        final Color color;
        if (noBattery) {
          icon = Icons.battery_unknown;
          color = Colors.grey;
        } else if (bleService.batteryOnUsb) {
          icon = Icons.battery_charging_full;
          color = AppColors.good;
        } else if (percent <= 10) {
          icon = Icons.battery_alert;
          color = AppColors.bad;
        } else {
          icon = percent >= 80 ? Icons.battery_full : percent >= 40 ? Icons.battery_5_bar : Icons.battery_2_bar;
          color = AppColors.text;
        }
        return Tooltip(
          message: noBattery
              ? 'No battery seen (switch off?)'
              : 'Headset battery ${(bleService.batteryMv / 1000).toStringAsFixed(2)} V',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 22),
              if (!noBattery)
                Text('$percent%', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
            ],
          ),
        );
      },
    );
  }
}

class _ConnectionStatus extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<BleService>(
      builder: (context, bleService, child) {
        final isConnected = bleService.isConnected;
        final status = bleService.statusMessage;
        final connectionState = bleService.connectionState;

        // Show prominent alert banner when disconnected
        if (!isConnected) {
          return _DisconnectedAlert(
            connectionState: connectionState,
            status: status,
            onTap: () => bleService.startManualScan(),
          );
        }

        // Connected: show compact status bar (with unworn warning if needed)
        final isUnworn = bleService.isUnworn;
        
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: isUnworn 
                ? AppColors.warnBg // Orange tint when unworn
                : AppColors.infoBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isUnworn 
                  ? AppColors.warn.withValues(alpha: 0.5) // Orange border when unworn
                  : AppColors.info.withValues(alpha: 0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(40),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isUnworn ? Icons.warning_amber_rounded : Icons.bluetooth_connected, 
                color: isUnworn ? AppColors.warn : AppColors.info, 
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  isUnworn 
                      ? 'Not detecting breath — check sensor is attached and under nostril'
                      : status,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isUnworn ? AppColors.warn : AppColors.text, 
                    fontSize: 14, 
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DisconnectedAlert extends StatelessWidget {
  final BleConnectionState connectionState;
  final String status;
  final VoidCallback onTap;

  const _DisconnectedAlert({
    required this.connectionState,
    required this.status,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bleService = context.read<BleService>();
    final isBluetoothOff = connectionState == BleConnectionState.bluetoothOff;
    final isScanning = connectionState == BleConnectionState.scanning ||
                       connectionState == BleConnectionState.connecting;

    // Determine colors and icons
    Color primaryColor;
    IconData icon;
    String title;
    
    if (isBluetoothOff) {
      primaryColor = AppColors.muted;
      icon = Icons.bluetooth_disabled;
      title = 'Bluetooth is Off';
    } else if (isScanning) {
      primaryColor = AppColors.info;
      icon = Icons.bluetooth_searching;
      title = 'Connecting...';
    } else {
      primaryColor = AppColors.warn; // Not found
      icon = Icons.bluetooth_disabled;
      title = 'Breath Sensor Not Found';
    }

    return GestureDetector(
      onTap: isBluetoothOff ? () => bleService.openBluetoothSettings() : (isScanning ? null : onTap),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: primaryColor.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: primaryColor.withOpacity(0.2),
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: primaryColor, size: 24),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: TextStyle(
                    color: primaryColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (!isScanning) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isBluetoothOff ? 'ENABLE BLUETOOTH' : 'TAP TO RETRY',
                  style: TextStyle(
                    color: primaryColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


class _CurrentModeIndicator extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<BleService>(
      builder: (context, bleService, child) {
        if (!bleService.isConnected) {
          return Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.infoBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.info.withValues(alpha: 0.5)),
            ),
            child: const Text(
              'Not connected: the glasses keep their last setting',
              style: TextStyle(
                color: AppColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          );
        }

        final mode = bleService.currentMode;
        String message;
        IconData icon;
        Color color = Colors.grey;

        switch (mode) {
          case BreathingMode.open:
            message = 'LEDs tracking your breath';
            icon = Icons.air;
            color = AppColors.good; // Darker for light theme
            break;
          case BreathingMode.heart:
            message = 'LEDs tracking your heartbeat';
            icon = Icons.favorite;
            color = AppColors.bad;
            break;
          case BreathingMode.off:
            message = 'Headset off (LEDs dark, sensing paused)';
            icon = Icons.power_settings_new;
            break;
          case BreathingMode.nudge:
            message = 'LEDs: alerts only';
            icon = Icons.notifications_active;
            color = AppColors.warn;
            break;
        }
        if (!bleService.modeKnown) {
          message = 'Waiting for the headset...';
          icon = Icons.bluetooth_searching;
          color = Colors.grey;
        }

        return Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 10),
              Text(
                message,
                style: TextStyle(color: color.withValues(alpha: 0.9), fontSize: 14, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        );
      },
    );
  }
}
