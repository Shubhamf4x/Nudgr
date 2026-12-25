import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../billing/play_access.dart';
import 'auth_provider.dart';

Future<void> confirmAccountDeletion(BuildContext context) async {
  final auth = context.read<AuthProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final password = await showDialog<String>(
    context: context,
    builder: (_) => _DeleteAccountDialog(
      google: auth.user?.isGoogleAccount ?? false,
      play: playEdition,
    ),
  );
  if (password == null) return;
  if (!await auth.deleteAccount(password: password) && messenger.mounted) {
    messenger.showSnackBar(
      SnackBar(content: Text(auth.error ?? 'Could not delete your account.')),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.google, required this.play});
  final bool google, play;
  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Delete account?'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.play
              ? 'This permanently deletes your account, synced records and access. Cancel any paid subscription in Google Play first. Deleting your account does not stop billing.'
              : 'This permanently deletes your account and its records, on this phone and in the cloud.',
        ),
        const SizedBox(height: 16),
        if (widget.google)
          const Text('Google will ask you to confirm your account.')
        else
          TextField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Your password'),
            onChanged: (_) => setState(() {}),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Keep account'),
      ),
      TextButton(
        onPressed: widget.google || _password.text.isNotEmpty
            ? () => Navigator.pop(context, _password.text)
            : null,
        child: const Text('Delete account'),
      ),
    ],
  );
}
