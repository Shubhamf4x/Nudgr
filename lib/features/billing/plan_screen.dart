import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/database_service.dart';
import '../../core/services/steps_service.dart';
import '../auth/auth_provider.dart';
import '../settings/legal_screens.dart';
import 'play_access.dart';

String planLabel(Access? access) => switch (access?.kind) {
  'trial' => 'Free until ${DateFormat.yMMMd().add_jm().format(access!.end!)}',
  'monthly' => 'Monthly plan',
  'yearly' => 'Yearly plan',
  'lifetime' => 'Lifetime access',
  'expired' => 'Choose your plan',
  _ => 'Verify your access',
};

class AccessGate extends StatelessWidget {
  const AccessGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final play = context.watch<PlayAccess>();
    final locked = !play.allowed || play.showTrial;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: TickerMode(enabled: !locked, child: child),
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

class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key, this.gate = false});
  final bool gate;

  @override
  Widget build(BuildContext context) {
    final play = context.watch<PlayAccess>();
    final access = play.access;
    final trial = play.allowed && access?.kind == 'trial';
    final expired = access?.kind == 'expired';
    final text = Theme.of(context).textTheme;
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nudgr'),
        automaticallyImplyLeading: !gate,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              children: [
                Text(
                  trial ? 'Your 7-day trial' : planLabel(access),
                  style: text.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                if (trial) ...[
                  Text(planLabel(access), style: text.titleMedium),
                  const SizedBox(height: 10),
                  const Text(
                    'Enjoy every feature. When your trial ends, choose a plan to continue. You won’t be charged automatically.',
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'India pricing · ₹79 monthly, ₹499 yearly or ₹999 lifetime. Prices elsewhere vary by region.',
                  ),
                  if (gate)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: FilledButton(
                        onPressed: play.continueTrial,
                        child: const Text('Continue free'),
                      ),
                    ),
                ] else if (expired) ...[
                  const Text(
                    'Your free trial has ended. Your records are still here. Choose a plan to continue using Nudgr.',
                  ),
                  const SizedBox(height: 20),
                  for (final entry in plans.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 18,
                          ),
                          title: Text(entry.value.$1, style: text.titleMedium),
                          subtitle: Text(
                            play.products[entry.key] == null
                                ? 'Unavailable'
                                : '${play.products[entry.key]!.storeProduct.priceString} ${entry.value.$4 == 'once' ? 'one time' : 'per ${entry.value.$4}'}',
                          ),
                          trailing: const Icon(Icons.arrow_forward_rounded),
                          enabled:
                              play.canBuy &&
                              play.products.containsKey(entry.key),
                          onTap: () => play.buy(entry.key),
                        ),
                      ),
                    ),
                  const Text(
                    'Monthly and yearly plans renew automatically until canceled in Google Play. Lifetime is a single payment. Review the final price in Google Play before you pay.',
                  ),
                ] else if (play.allowed)
                  Text(
                    access!.kind == 'lifetime'
                        ? 'One payment. No renewals.'
                        : 'Access through ${DateFormat.yMMMd().add_jm().format(access.end!)}. Check renewal or cancellation details in Google Play.',
                  )
                else
                  Text(
                    play.checking ? 'Checking your plan…' : 'Connect to the internet to confirm your plan. Your records remain on this device.',
                  ),
                const SizedBox(height: 16),
                if (play.busy || play.checking) const LinearProgressIndicator(),
                if (play.message != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(play.message!),
                  ),
                if (!trial || !gate) ...[
                  OutlinedButton(
                    onPressed: play.checking || play.busy
                        ? null
                        : () => play.refresh(restore: true),
                    child: const Text('Restore purchases'),
                  ),
                  if (play.message != null)
                    TextButton(
                      onPressed: play.checking || play.busy
                          ? null
                          : () => play.refresh(),
                      child: const Text('Retry'),
                    ),
                  TextButton(
                    onPressed: () async {
                      final ok = await launchUrl(
                        Uri.https(
                          'play.google.com',
                          '/store/account/subscriptions',
                        ),
                        mode: LaunchMode.externalApplication,
                      );
                      if (!ok && context.mounted) {
                        _notice(context, 'Open Subscriptions in Google Play.');
                      }
                    },
                    child: const Text('Manage subscriptions'),
                  ),
                ],
                if (gate && !trial)
                  TextButton(
                    onPressed: () => open(const _Records()),
                    child: const Text('View and copy my records'),
                  ),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () => open(const PrivacyPolicyScreen()),
                      child: const Text('Privacy'),
                    ),
                    TextButton(
                      onPressed: () => open(const TermsOfServiceScreen()),
                      child: const Text('Terms'),
                    ),
                  ],
                ),
                if (gate) ...[
                  TextButton(
                    onPressed: () async {
                      try {
                        await context.read<AuthProvider>().logout();
                      } catch (_) {
                        if (context.mounted) {
                          _notice(context, 'Could not sign out. Please retry.');
                        }
                      }
                    },
                    child: const Text('Sign out'),
                  ),
                  TextButton(
                    onPressed: () => _delete(context),
                    child: const Text('Delete account'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _notice(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _delete(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'Cancel subscriptions in Google Play first. Deletion permanently removes your account, records and access. It does not cancel billing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep account'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed == true &&
        context.mounted &&
        !await auth.deleteAccount() &&
        context.mounted) {
      _notice(context, auth.error ?? 'Please sign in again and retry.');
    }
  }
}

class _Records extends StatelessWidget {
  const _Records();
  @override
  Widget build(BuildContext context) {
    final db = DatabaseService.getInstance();
    final owner = context.read<PlayAccess>().uid;
    return Scaffold(
      appBar: AppBar(title: const Text('On this device')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (db.getDataOwnerUid() == owner)
              SelectableText(
                const JsonEncoder.withIndent('  ').convert({
                  'tasks': db.getTasks(),
                  'notes': db.getNotes(),
                  'categories': db.getCategories(),
                  'focus': db.getFocusSessions(),
                  'meals': db.getFoodDiary(),
                  'targets': db.nutritionTargets,
                  'steps': StepsService.getInstance().getStepHistory(),
                }),
              )
            else
              const Text('No local records available for this account.'),
          ],
        ),
      ),
    );
  }
}
