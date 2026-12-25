import 'package:flutter/material.dart';

import '../../core/theme/app_text_styles.dart';
import '../billing/play_access.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _LegalScreen(
      title: 'Privacy Policy',
      lastUpdated: 'December 25, 2026',
      sections: [
        ..._privacySections,
        if (playEdition)
          (
            'Google Play purchases',
            [
              'Google Play processes payments. Firebase stores a billing profile timestamp and a random customer ID. RevenueCat uses this ID, purchase records and device information to verify and restore access. Nudgr does not collect card details.',
              'If you start a free trial, Nudgr sends your random customer ID to its trial server, hosted by Cloudflare, which asks RevenueCat to turn off renewal. The server does not store it.',
            ],
          ),
      ],
    );
  }
}

class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _LegalScreen(
      title: 'Terms of Service',
      lastUpdated: 'December 25, 2026',
      sections: [
        ..._termsSections,
        if (playEdition)
          (
            'Trial and billing',
            [
              'New customers can start one seven-day trial for ₹0, through Google Play or, when Google Play does not offer it, in Nudgr. A trial started in Nudgr needs no payment details and never renews. For a Google Play trial, Nudgr turns off renewal after it starts. If that is delayed, Nudgr keeps trying and tells you, and you can cancel in Google Play. A Google Play trial that is not canceled before it ends renews at the monthly price.',
              'Choose a paid plan to continue after the trial. Sign in with the same Nudgr account to use your plan on another device.',
              'Monthly and yearly subscriptions renew until canceled in Google Play. Lifetime is a one-time purchase for this account. Deleting your account ends access but does not cancel billing. Request refunds through Google Play.',
              'An internet connection is required for activation and at least once every 24 hours for verification.',
            ],
          ),
      ],
    );
  }
}

const List<(String, List<String>)> _privacySections = [
  (
    'Account',
    [
      'Firebase handles sign-in. Nudgr stores your email, username and profile details. Username sign-in uses profiles saved on this device. On a new device, use email or Google.',
    ],
  ),
  (
    'Storage and sync',
    [
      'Nudgr syncs tasks, notes, categories, focus sessions, daily step totals, meal logs, nutrition targets and your profile photo to your account through Firebase.',
      'Hourly steps and active minutes stay in app storage. Device backups may include local records. Your theme stays on this installation.',
    ],
  ),
  (
    'Permissions',
    [
      'With permission, Nudgr reads steps from your phone. Android shows ongoing progress. On iOS, Motion & Fitness updates your total when you return. You can revoke access in Settings.',
      'Camera and photo access let you choose a profile picture. Manage permissions in device settings.',
    ],
  ),
  (
    'Other services',
    [
      'The GitHub edition checks GitHub for updates. Firebase processes account and security information. Nudgr has no ads and does not sell personal data.',
    ],
  ),
  (
    'Your choices',
    [
      'Delete account in Profile removes your sign-in, synced records and the account records on this device. Copies on other devices stay until you clear them. Uninstalling does not delete your account. For other privacy requests, use the form on the Nudgr website.',
    ],
  ),
];

const List<(String, List<String>)> _termsSections = [
  (
    'Using Nudgr',
    [
      'By using Nudgr, you accept these terms. You must be at least 13 and meet the minimum age where you live. Keep your account secure.',
      'Use Nudgr lawfully. Do not access other accounts, bypass security or interfere with the service. Misuse may result in suspension.',
    ],
  ),
  (
    'Your content',
    [
      'You keep ownership of your content and allow Nudgr to store and process it to provide the features you use. Keep a separate copy of important records.',
    ],
  ),
  (
    'Activity and nutrition',
    [
      'Step counts, activity, distance, calories and nutrition values are estimates for personal use. Device settings and sensor availability affect results. Consult a qualified professional for medical advice.',
    ],
  ),
  (
    'Availability and responsibility',
    [
      'Nudgr is provided as available. Where permitted by law, the developer disclaims warranties and liability for indirect losses. Your statutory rights remain unchanged.',
    ],
  ),
  (
    'Changes and account closure',
    [
      'Updated terms appear here with a revised date. You can delete your account in Profile. See the Privacy Policy for details on stored data.',
    ],
  ),
];

class _LegalScreen extends StatelessWidget {
  final String title;
  final String lastUpdated;
  final List<(String, List<String>)> sections;

  const _LegalScreen({
    required this.title,
    required this.lastUpdated,
    required this.sections,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final subtextColor = isDark ? Colors.white70 : Colors.black54;
    final cardColor = Theme.of(context).cardTheme.color;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: textColor,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          title,
          style: AppTextStyles.googleSans(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Last updated: $lastUpdated',
              style: AppTextStyles.googleSans(
                fontSize: 12,
                color: subtextColor,
              ),
            ),
            const SizedBox(height: 20),
            ...sections.map(
              (section) => Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.$1,
                      style: AppTextStyles.googleSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < section.$2.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            Text(
                              section.$2[i],
                              style: AppTextStyles.googleSans(
                                fontSize: 13.5,
                                height: 1.5,
                                color: textColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
