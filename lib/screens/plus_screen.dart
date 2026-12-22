import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/theme.dart';
import '../services/ai_enhance_service.dart';
import '../services/purchases_service.dart';
import '../widgets/sign_in_sheet.dart';

/// Apple's standard licence (Terms of Use), and the privacy policy: both
/// linked from the Plus screen, as the stores require. Empty: not shown.
const kTermsUrl = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
const kPrivacyUrl = ''; // TODO: the website's privacy policy (with its AI section)

/// Opens Inner Lands Plus. Returns true if something was bought or restored
/// (so the caller can refresh the credits).
Future<bool> openPlus(BuildContext context) async {
  final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PlusScreen()));
  return done ?? false;
}

/// Inner Lands Plus, a content subscription (lib/config/plus_access.dart):
/// the Explore and Envision meditations, the Paper and Deep Blue looks,
/// Advanced drawing, and 40 AI images a month (monthly or yearly); top-ups
/// for subscribers. Prices come from the store, in the person's own currency.
class PlusScreen extends StatefulWidget {
  /// Default: [PurchasesService.instance] and [AiEnhanceService.instance].
  final PurchasesService? purchases;
  final AiEnhanceService? ai;
  const PlusScreen({super.key, this.purchases, this.ai});

  @override
  State<PlusScreen> createState() => _PlusScreenState();
}

class _PlusScreenState extends State<PlusScreen> {
  late final PurchasesService _shop = widget.purchases ?? PurchasesService.instance!;
  late final AiEnhanceService? _ai = widget.ai ?? AiEnhanceService.instance;

  List<PlusProduct> _plans = const [], _topups = const [];
  bool _loading = true, _busy = false, _plus = false;
  int? _credits;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final plans = await _shop.plans();
      final topups = await _shop.topups();
      final ai = _ai;
      int? credits;
      var plus = false;
      if (ai != null && ai.account.value?.ready == true) {
        credits = await ai.credits();
        plus = ai.plus;
      }
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _topups = topups;
        _credits = credits;
        _plus = plus;
        _loading = false;
        _error = plans.isEmpty ? "Plus isn't available just now. Please try again later." : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = "Couldn't reach the store. Please check your connection.";
      });
    }
  }

  /// Purchases are made under the person's account (so they follow them):
  /// sign in first.
  Future<bool> _signedIn() async {
    final ai = _ai;
    if (ai == null) return true;
    if (ai.account.value?.ready == true) return true;
    return ensureSignedIn(context, ai);
  }

  Future<void> _buy(PlusProduct p) async {
    if (_busy || !await _signedIn() || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await _shop.buy(p);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r) {
      case BuyResult.bought:
        // (Plus's meditations, looks and tools open at once)
        await PurchasesService.refreshPlus();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(p.isPlan ? 'Welcome to Plus. Everything is open.' : 'Thank you. Your images are on their way.')));
        await _waitForCredits();
        if (mounted) Navigator.of(context).pop(true);
      case BuyResult.cancelled:
        break;
      case BuyResult.failed:
        setState(() => _error = "The purchase didn't go through. You haven't been charged.");
    }
  }

  /// The store tells the server, which adds the images: a few seconds.
  Future<void> _waitForCredits() async {
    final ai = _ai;
    if (ai == null) return;
    final before = _credits ?? 0;
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      try {
        if (await ai.credits() > before) return;
      } catch (_) {}
    }
  }

  Future<void> _restore() async {
    if (_busy || !await _signedIn() || !mounted) return;
    setState(() => _busy = true);
    bool plus;
    try {
      plus = await _shop.restore();
    } catch (_) {
      plus = false;
    }
    await PurchasesService.refreshPlus();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(plus ? 'Plus restored.' : 'No earlier purchases were found for this account.')));
    if (plus) {
      await _waitForCredits();
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.inkText, soft = AppTheme.inkTextSoft;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: ink,
        title: Text('Inner Lands Plus', style: TextStyle(color: ink, fontWeight: FontWeight.w600)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _loading
                ? Center(child: CircularProgressIndicator(color: AppTheme.primary))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: [
                      Icon(Icons.auto_awesome, size: 44, color: AppTheme.primary),
                      const SizedBox(height: 12),
                      for (final line in const [
                        'Every Explore and Envision meditation, and new ones as they come',
                        'The Paper and Deep Blue looks',
                        'Advanced drawing tools',
                        'Plus 40 AI images every month, and top-ups that never expire',
                        'Cancel any time in your store account',
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.check, size: 20, color: AppTheme.primary),
                              const SizedBox(width: 10),
                              Expanded(child: Text(line, style: TextStyle(color: ink, fontSize: 15))),
                            ],
                          ),
                        ),
                      if (_credits != null) ...[
                        const SizedBox(height: 10),
                        Text('You have $_credits ${_credits == 1 ? 'image' : 'images'} left.',
                            style: TextStyle(color: soft, fontSize: 13)),
                      ],
                      const SizedBox(height: 20),
                      if (_plus)
                        _Card(
                          child: Row(
                            children: [
                              Icon(Icons.verified, color: AppTheme.primary),
                              const SizedBox(width: 10),
                              Expanded(child: Text("You have Plus", style: TextStyle(color: ink, fontWeight: FontWeight.w600))),
                              TextButton(onPressed: () => _open(_shop.manageUrl), child: const Text('Manage')),
                            ],
                          ),
                        )
                      else
                        for (final p in _plans)
                          _Card(
                            onTap: _busy ? null : () => _buy(p),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.yearly ? 'Yearly' : 'Monthly',
                                          style: TextStyle(color: ink, fontSize: 17, fontWeight: FontWeight.w600)),
                                      Text(p.yearly ? 'Everything in Plus, billed once a year' : 'Everything in Plus',
                                          style: TextStyle(color: soft, fontSize: 13)),
                                    ],
                                  ),
                                ),
                                Text('${p.price}${p.yearly ? ' / year' : ' / month'}',
                                    style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                      // top-ups: for subscribers
                      if (_plus && _topups.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text('Top up', style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        for (final p in _topups)
                          _Card(
                            onTap: _busy ? null : () => _buy(p),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('${p.images} images',
                                      style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w600)),
                                ),
                                Text(p.price, style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: TextStyle(color: AppTheme.accent, fontSize: 14)),
                      ],
                      if (_busy) ...[
                        const SizedBox(height: 16),
                        Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                      ],
                      const SizedBox(height: 16),
                      Center(
                        child: TextButton(
                          onPressed: _busy ? null : _restore,
                          child: const Text('Restore purchases'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Plus renews automatically until you cancel it in your '
                        '${Theme.of(context).platform == TargetPlatform.iOS ? 'App Store' : 'Google Play'} account settings, '
                        'at least a day before the end of the period. Payment is taken from your store account when you '
                        'confirm.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: soft, fontSize: 12, height: 1.4),
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          TextButton(onPressed: () => _open(kTermsUrl), child: const Text('Terms of Use')),
                          if (kPrivacyUrl.isNotEmpty)
                            TextButton(onPressed: () => _open(kPrivacyUrl), child: const Text('Privacy Policy')),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _Card({required this.child, this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: AppTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppTheme.primary.withValues(alpha: 0.5)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      );
}
