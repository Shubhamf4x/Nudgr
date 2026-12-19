import '../models/note_text.dart';
import '../../core/theme/app_text_styles.dart';

import 'package:flutter/material.dart';

import '../../shared/models/note_model.dart';
import '../../core/utils/helpers.dart';

class NoteCard extends StatelessWidget {
  final NoteModel note;
  final VoidCallback? onTap;

  const NoteCard({super.key, required this.note, this.onTap});

  @override
  Widget build(BuildContext context) {
    final parsed = NoteText.decode(note.content);
    final hasContent = parsed.plain.trim().isNotEmpty;
    final previewLines = hasContent ? parsed.plain.split('\n').length : 0;
    final maxLines = previewLines < 2
        ? 3
        : previewLines < 5
        ? 5
        : 7;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color:
              Theme.of(context).cardTheme.color ??
              Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    note.title,
                    style: AppTextStyles.googleSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (note.isPinned)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.push_pin_rounded,
                      size: 14,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
              ],
            ),
            if (hasContent) ...[
              const SizedBox(height: 8),
              RichText(
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                text: parsed.span(Theme.of(context).textTheme.bodyMedium!),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              Helpers.formatRelativeTime(note.updatedAt),
              style: AppTextStyles.googleSans(
                fontSize: 10,
                color: Colors.grey.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
