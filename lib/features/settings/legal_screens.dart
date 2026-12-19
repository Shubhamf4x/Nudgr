import 'package:flutter/material.dart';

import '../../core/theme/app_text_styles.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalScreen(
      title: 'Privacy Policy',
      lastUpdated: 'December 2, 2026',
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
      lastUpdated: 'December 2, 2026',
      sections: _termsSections,
    );
  }
}

const List<(String, List<String>)> _privacySections = [
  (
    'Your account',
    [
      'Firebase handles sign-in. Nudgr stores your email, username and profile details. Username sign-in uses a public lookup that returns the email linked to a username.',
    ],
  ),
  (
    'Storage and sync',
    [
      'Google sign-in syncs tasks, notes, categories, focus sessions, step history and your profile, including your cropped photo. With email sign-in, activity records stay in app storage.',
      'NutriTracker entries and targets stay out of Nudgr cloud sync. Android may back up local records according to your device settings. Your theme is saved for this installation.',
    ],
  ),
  (
    'Permissions and services',
    [
      'Physical activity access counts steps. Notifications show reminders and step progress. Camera or gallery access lets you choose a profile photo. You can change permissions in device settings.',
      'Update checks contact GitHub. Firebase processes service and security diagnostics. Nudgr does not sell personal data or show ads.',
    ],
  ),
  (
    'Deletion and privacy requests',
    [
      'Choose Delete account in Profile to delete your sign-in and local account records. Uninstalling alone leaves cloud records in place. For help with cloud deletion or privacy requests, contact the developer through the channel where you obtained Nudgr.',
    ],
  ),
];

const List<(String, List<String>)> _termsSections = [
  (
    'Using Nudgr',
    [
      'By using Nudgr, you agree to these terms. You must be at least 13 and meet the minimum age required where you live. Keep your sign-in details secure.',
    ],
  ),
  (
    'Your content',
    [
      'You own your content. You permit Nudgr to store and process it to provide the features you use, including account sync.',
      'Use Nudgr lawfully. Do not access other accounts, bypass security controls or disrupt the service. Access may be suspended for misuse.',
    ],
  ),
  (
    'Activity and nutrition',
    [
      'Step counts and nutrition totals are estimates for personal tracking. They are not medical advice.',
    ],
  ),
  (
    'Availability and liability',
    [
      'Nudgr is provided as available. Keep a separate copy of important records. Where permitted by law, the developer disclaims warranties and liability for indirect losses. Your statutory rights remain in effect.',
    ],
  ),
  (
    'Ending use and changes',
    [
      'You can delete your account from Profile. The Privacy Policy explains how your data is handled. Revised terms will appear here with an updated date.',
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
