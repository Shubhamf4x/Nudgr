import 'package:flutter/material.dart';

import '../../core/theme/app_text_styles.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalScreen(
      title: 'Privacy Policy',
      lastUpdated: 'December 20, 2026',
      sections: _privacySections,
    );
  }
}

class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalScreen(
      title: 'Terms of Service',
      lastUpdated: 'December 20, 2026',
      sections: _termsSections,
    );
  }
}

const List<(String, List<String>)> _privacySections = [
  (
    'Account',
    [
      'Firebase handles sign-in. Nudgr stores your email, username and profile details. Anyone who knows your username can look up the associated email through the sign-in service.',
    ],
  ),
  (
    'Storage and sync',
    [
      'With Google sign-in, Nudgr syncs tasks, notes, categories, focus sessions, daily step totals and your profile photo. With email sign-in, activity records stay on your device.',
      'Meal logs, nutrition targets, hourly steps and active minutes stay in app storage. Android backups may include local records. Your theme stays on this installation.',
    ],
  ),
  (
    'Permissions',
    [
      'Physical activity access lets Nudgr count steps in the background, including while your screen is locked. Tracking starts automatically once you grant access. You can revoke access in Android settings. Notifications show progress and reminders.',
      'Camera and photo access let you choose a profile picture. Manage permissions in Android settings.',
    ],
  ),
  (
    'Other services',
    [
      'Update checks contact GitHub. Firebase processes account and security information. Nudgr has no ads and does not sell personal data.',
    ],
  ),
  (
    'Your choices',
    [
      'Delete account in Profile removes your sign-in and local account records. Cloud records may remain. Uninstalling does not delete them. For privacy or cloud deletion requests, contact the developer through the channel where you obtained Nudgr.',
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
