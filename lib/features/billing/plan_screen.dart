import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth/auth_provider.dart';
import '../auth/delete_account.dart';
import '../settings/legal_screens.dart';
import 'play_access.dart';

String planLabel(Access? access) => switch (access?.kind) {
  'trial' => 'Free until ${DateFormat.yMMMd().add_jm().format(access!.end!)}',
  'review' => 'Review access',
  'monthly' => 'Monthly plan',
  'yearly' => 'Yearly plan',
  'lifetime' => 'Lifetime access',
  'eligible' || 'expired' => 'Choose your plan',
  _ => 'Verify your access',
};

class AccessGate extends StatelessWidget {
  const AccessGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final play = context.watch<PlayAccess>();
    final locked = !play.allowed;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: TickerMode(
              enabled: !locked,
              child: Column(
                children: [
                  Expanded(child: child),
                  if (play.renewalPending && !play.busy && !play.checking)
                    const _RenewalNotice(),
                ],
              ),
            ),
          ),
        ),
        if (locked)
          HeroControllerScope.none(
            child: ScaffoldMessenger(
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute(
                  builder: (_) => const PlanScreen(gate: true),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Future<bool> openSubscriptions() async {
  try {
    return await launchUrl(
      Uri.https('play.google.com', '/store/account/subscriptions'),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    return false;
  }
}

class _RenewalNotice extends StatelessWidget {
  const _RenewalNotice();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.errorContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Nudgr hasn’t turned off your trial renewal yet and is still trying. To be sure you aren’t charged, cancel it in Google Play.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onErrorContainer),
                ),
              ),
              const TextButton(
                onPressed: openSubscriptions,
                child: Text('Google Play'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, this.gate = false});
  final bool gate;
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

enum _Action { manage, logout, delete }

class _PlanScreenState extends State<PlanScreen> {
  String? _selected;

  Future<void> _action(_Action action) async {
    if (action == _Action.delete) return confirmAccountDeletion(context);
    if (action == _Action.logout) {
      try {
        await context.read<AuthProvider>().logout();
      } catch (_) {
        if (mounted) _notice(context, 'Could not sign out. Please retry.');
      }
      return;
    }
    if (await openSubscriptions()) return;
    if (mounted) _notice(context, 'Open Subscriptions in Google Play.');
  }

  @override
  Widget build(BuildContext context) {
    final play = context.watch<PlayAccess>();
    final access = play.access;
    final trial = play.allowed && access?.kind == 'trial';
    final choosing = access?.canChoosePlan == true;
    final loading = play.busy || play.checking;
    final text = Theme.of(context).textTheme;
    final ink = Theme.of(context).colorScheme.onSurface;
    final selected = play.products.containsKey(_selected)
        ? _selected
        : plans.keys.where(play.products.containsKey).firstOrNull;
    final yearly = play.products['nudgr_yearly']?.storeProduct;
    final monthly = play.products['nudgr_monthly']?.storeProduct;
    final saving =
        yearly != null &&
            monthly != null &&
            monthly.price > 0 &&
            yearly.currencyCode == monthly.currencyCode
        ? (100 * (1 - yearly.price / (12 * monthly.price))).floor()
        : 0;
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nudgr'),
        centerTitle: true,
        automaticallyImplyLeading: !widget.gate,
        actions: [
          PopupMenuButton<_Action>(
            tooltip: 'Account options',
            enabled: !play.busy,
            onSelected: _action,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: _Action.manage,
                child: Text('Manage subscriptions'),
              ),
              if (widget.gate) ...const [
                PopupMenuItem(value: _Action.logout, child: Text('Sign out')),
                PopupMenuItem(
                  value: _Action.delete,
                  child: Text('Delete account'),
                ),
              ],
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: CustomPaint(
                      size: Size(168, choosing ? 72 : 100),
                      painter: _Trophy(ink),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    trial
                        ? 'Upgrade your plan'
                        : choosing
                        ? 'Nudgr Premium'
                        : planLabel(access),
                    textAlign: TextAlign.center,
                    style: text.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    trial
                        ? planLabel(access)
                        : choosing
                        ? 'Tasks & calendar  ·  Notes & focus\nStep tracking  ·  NutriTracker  ·  World time'
                        : access?.kind == 'review'
                        ? 'Complimentary access for app review.'
                        : play.allowed
                        ? (access!.kind == 'lifetime'
                              ? 'One payment. No renewals.'
                              : 'Access through ${DateFormat.yMMMd().add_jm().format(access.end!)}.')
                        : play.checking
                        ? 'Checking your plan…'
                        : 'Connect to the internet to confirm your plan.',
                    textAlign: TextAlign.center,
                    style: text.bodyLarge?.copyWith(
                      color: ink.withValues(alpha: .74),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (choosing) ...[
                    if (trial)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 20),
                        child: Text(
                          'Upgrade now or keep using your free trial. If you buy today, billing starts immediately.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final id in plans.keys)
                      _PlanCard(
                        title: plans[id]!.$1,
                        price: play.products[id]?.storeProduct.priceString,
                        period: switch (id) {
                          'nudgr_yearly' => 'per year',
                          'nudgr_monthly' => 'per month',
                          _ => 'one time',
                        },
                        badge: id == 'nudgr_yearly' && saving > 0
                            ? 'Save $saving%'
                            : null,
                        selected: selected == id,
                        onTap: play.canBuy && play.products.containsKey(id)
                            ? () => setState(() => _selected = id)
                            : null,
                      ),
                    if (play.canStartTrial) ...[
                      Center(
                        child: TextButton(
                          onPressed: loading
                              ? null
                              : !play.trialInGooglePlay
                              ? () => _confirmTrial(play)
                              : play.canBuy
                              ? play.startTrial
                              : null,
                          child: Text(
                            '7 days trial',
                            style: text.bodySmall?.copyWith(
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ),
                      Text(
                        play.trialInGooglePlay
                            ? '₹0 today. Nudgr turns off renewal as soon as your trial starts. Google Play shows the monthly price that would normally follow.'
                            : '₹0. No payment details needed and nothing renews.',
                        style: text.bodySmall?.copyWith(
                          color: ink.withValues(alpha: .74),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 14),
                    ],
                    Text(
                      selected == 'nudgr_lifetime'
                          ? 'Pay once for lifetime access.'
                          : '${plans[selected]?.$1 ?? 'Your plan'} renews automatically until canceled in Google Play.',
                      style: text.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ] else if (play.allowed &&
                      ['monthly', 'yearly'].contains(access?.kind))
                    TextButton(
                      onPressed: () => _action(_Action.manage),
                      child: const Text('Manage subscriptions'),
                    ),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 14),
                      child: LinearProgressIndicator(),
                    ),
                  if (play.message != null) ...[
                    const SizedBox(height: 12),
                    Text(play.message!, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: loading ? null : () => play.refresh(),
                      child: const Text('Retry'),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (choosing)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                        backgroundColor: ink,
                        foregroundColor: Theme.of(context).colorScheme.surface,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: selected != null && play.canBuy
                          ? () => play.buy(selected)
                          : null,
                      child: Text(
                        trial ? 'Upgrade with Google Play' : 'Continue',
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => open(const TermsOfServiceScreen()),
                        child: const Text('Terms'),
                      ),
                      TextButton(
                        onPressed: () => open(const PrivacyPolicyScreen()),
                        child: const Text('Privacy'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmTrial(PlayAccess play) async {
    final confirmed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const _TrialReview()));
    if (mounted && confirmed == true) await play.confirmTrial();
  }

  void _notice(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class _TrialReview extends StatelessWidget {
  const _TrialReview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('7 days trial'), centerTitle: true),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('Nudgr Premium', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 10),
                const Text('7 days of full access, starting when you confirm.'),
                const SizedBox(height: 24),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Total today'),
                  trailing: Text('₹0', style: theme.textTheme.titleLarge),
                ),
                const Divider(),
                const SizedBox(height: 16),
                const Text(
                  'No payment details needed. When your trial ends, choose a plan to continue. You won’t be charged automatically.',
                ),
                const SizedBox(height: 12),
                const Text('One trial per Nudgr account.'),
                const SizedBox(height: 30),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: theme.colorScheme.onSurface,
                    foregroundColor: theme.colorScheme.surface,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Start for ₹0'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.period,
    required this.badge,
    required this.selected,
    required this.onTap,
  });
  final String title, period;
  final String? price, badge;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;
    final surface = theme.colorScheme.surface;
    final bold = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return Semantics(
      selected: selected,
      button: true,
      enabled: onTap != null,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: surface,
              elevation: 4,
              shadowColor: Colors.black.withValues(alpha: .22),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(19),
                side: BorderSide(
                  color: selected ? ink : ink.withValues(alpha: .10),
                  width: selected ? 1.7 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(title, style: bold)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                price ?? 'Unavailable',
                                textAlign: TextAlign.end,
                                style: bold,
                              ),
                              if (price != null)
                                Text(period, style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (badge != null)
              Positioned(
                right: 18,
                top: -12,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      child: Text(
                        badge!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: surface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Trophy extends CustomPainter {
  const _Trophy(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / 120;
    canvas.translate(size.width / 2, 0);
    canvas.scale(s);
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(-31, 16)
        ..quadraticBezierTo(0, 10, 31, 16)
        ..cubicTo(29, 94, -29, 94, -31, 16)
        ..close()
        ..moveTo(-31, 16)
        ..quadraticBezierTo(0, 22, 31, 16)
        ..moveTo(-25, 98)
        ..lineTo(25, 98)
        ..lineTo(29, 109)
        ..lineTo(-29, 109)
        ..close()
        ..moveTo(-16, 103.5)
        ..lineTo(16, 103.5),
      pen,
    );
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      canvas.drawPath(
        Path()
          ..moveTo(31, 24)
          ..cubicTo(61, -2, 62, 53, 21, 56)
          ..moveTo(31, 31)
          ..cubicTo(51, 10, 54, 44, 25, 49)
          ..moveTo(5, 72)
          ..quadraticBezierTo(4, 89, 18, 92)
          ..lineTo(18, 98)
          ..moveTo(64, 48)
          ..lineTo(64, 62)
          ..moveTo(58, 55)
          ..lineTo(70, 55)
          ..moveTo(40, 77)
          ..lineTo(40, 85)
          ..moveTo(36, 81)
          ..lineTo(44, 81),
        pen,
      );
      canvas.restore();
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, 29)
        ..lineTo(4, 37)
        ..lineTo(13, 39)
        ..lineTo(7, 45)
        ..lineTo(8, 54)
        ..lineTo(0, 50)
        ..lineTo(-8, 54)
        ..lineTo(-7, 45)
        ..lineTo(-13, 39)
        ..lineTo(-4, 37)
        ..close(),
      pen,
    );
  }

  @override
  bool shouldRepaint(_Trophy oldDelegate) => oldDelegate.ink != ink;
}
