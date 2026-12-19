import '../../core/theme/app_text_styles.dart';
import '../../core/constants/color_constants.dart';
import '../../core/utils/validators.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../shared/models/note_model.dart';
import 'notes_provider.dart';

import '../../shared/models/note_text.dart';

class NoteEditorScreen extends StatefulWidget {
  final NoteModel? note;

  const NoteEditorScreen({super.key, this.note});

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late TextEditingController _titleController;
  late NoteController _contentController;
  late FocusNode _contentFocusNode;
  bool _isPinned = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.note?.title ?? '');
    _contentController = NoteController(widget.note?.content ?? '');
    _contentFocusNode = FocusNode();
    _isPinned = widget.note?.isPinned ?? false;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _contentFocusNode.dispose();
    super.dispose();
  }

  bool _saving = false;
  Future<void> _saveAndClose() async {
    if (_saving || _saved) return;
    _saving = true;
    try {
      await _saveNote();
      if (!mounted) return;
      _saved = true;
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is FormatException
                  ? e.message
                  : 'Could not save this note. Please try again.',
            ),
          ),
        );
      }
    } finally {
      _saving = false;
    }
  }

  Future<void> _saveNote() async {
    final now = DateTime.now();
    final provider = context.read<NotesProvider>();

    final title = InputValidators.clampLength(
      _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : 'Untitled',
      InputValidators.maxNoteTitleLength,
    );
    final content = _contentController.encoded;
    if (content.length > InputValidators.maxNoteContentLength) {
      throw const FormatException(
        'Shorten the note or remove some formatting before saving.',
      );
    }
    if (widget.note != null) {
      final updated = widget.note!.copyWith(
        title: title,
        content: content,
        isPinned: _isPinned,
        updatedAt: now,
        isSynced: false,
      );
      await provider.updateNote(updated);
    } else {
      if (title == 'Untitled' && content.trim().isEmpty) return;

      await provider.addNote(
        NoteModel(
          id: const Uuid().v4(),
          title: title,
          content: content,
          isPinned: _isPinned,
          userId: '',
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = colors.surface;
    final textColor = colors.onSurface;
    final hintColor = colors.onSurfaceVariant;

    return PopScope(
      canPop: _saved,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _saveAndClose();
      },
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: bgColor,
          elevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: textColor,
            ),
            onPressed: () async {
              await _saveAndClose();
            },
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.note != null ? 'Edit note' : 'New note',
                style: AppTextStyles.googleSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: Icon(Icons.check_rounded, size: 22, color: textColor),
              onPressed: () async {
                await _saveAndClose();
              },
            ),
            IconButton(
              icon: Icon(
                Icons.push_pin_rounded,
                size: 20,
                color: _isPinned
                    ? Theme.of(context).colorScheme.primary
                    : textColor,
              ),
              onPressed: () => setState(() => _isPinned = !_isPinned),
            ),
            if (widget.note != null)
              IconButton(
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: textColor,
                ),
                onPressed: () async {
                  if (widget.note == null) return;
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: cardColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      title: Text(
                        'Delete Note',
                        style: AppTextStyles.googleSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      content: Text(
                        'Are you sure you want to delete this note?',
                        style: AppTextStyles.googleSans(fontSize: 14),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text(
                            'Cancel',
                            style: AppTextStyles.googleSans(color: Colors.grey),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text(
                            'Delete',
                            style: AppTextStyles.googleSans(
                              color: ColorConstants.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true) return;
                  if (!mounted) return;
                  try {
                    await this.context.read<NotesProvider>().deleteNote(
                      widget.note!.id,
                    );
                  } catch (_) {
                    if (mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not delete note. Please try again.',
                          ),
                        ),
                      );
                    }
                    return;
                  }
                  if (!mounted) return;
                  _saved = true;
                  Navigator.pop(this.context);
                },
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  controller: _titleController,
                  style: AppTextStyles.googleSans(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Title',
                    hintStyle: AppTextStyles.googleSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: hintColor,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    isDense: true,
                  ),
                  maxLines: null,
                ),
              ),
              _buildFormatToolbar(cardColor, textColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: TextField(
                    controller: _contentController,
                    focusNode: _contentFocusNode,
                    style: AppTextStyles.googleSans(
                      fontSize: 15,
                      height: 1.6,
                      color: textColor,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Start typing...',
                      hintStyle: AppTextStyles.googleSans(
                        fontSize: 15,
                        color: hintColor,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.all(16),
                      isDense: true,
                    ),
                    maxLines: null,
                    expands: true,
                    keyboardType: TextInputType.multiline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFormatToolbar(Color cardColor, Color textColor) {
    return Container(
      height: 44,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildBtn(Icons.format_bold_rounded, 'Bold', 'b', textColor),
            _buildBtn(Icons.format_italic_rounded, 'Italic', 'i', textColor),
            _buildBtn(
              Icons.format_underline_rounded,
              'Underline',
              'u',
              textColor,
            ),
            _buildBtn(Icons.strikethrough_s_rounded, 'Strike', 's', textColor),
            _divider(textColor),
            _buildBtn(
              Icons.format_list_bulleted_rounded,
              'Bullet',
              '- ',
              textColor,
            ),
            _buildBtn(
              Icons.format_list_numbered_rounded,
              'Number',
              '1. ',
              textColor,
            ),
            _divider(textColor),
            _buildBtn(Icons.code_rounded, 'Code', 'code', textColor),
          ],
        ),
      ),
    );
  }

  Widget _buildBtn(IconData icon, String tooltip, String tag, Color color) {
    final isLinePrefix = tag == '- ' || tag == '1. ';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: IconButton(
        icon: ListenableBuilder(
          listenable: _contentController,
          builder: (context, _) {
            final active = !isLinePrefix && _contentController.active(tag);
            final scheme = Theme.of(context).colorScheme;
            return DecoratedBox(
              decoration: BoxDecoration(
                color: active ? scheme.primary : null,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(
                  icon,
                  size: 18,
                  color: active ? scheme.onPrimary : scheme.onSurface,
                ),
              ),
            );
          },
        ),
        tooltip: tooltip,
        onPressed: () {
          if (isLinePrefix) {
            _contentController.list(tag == '1. ');
          } else {
            _contentController.toggle(tag);
          }
          _contentFocusNode.requestFocus();
        },
        style: IconButton.styleFrom(
          foregroundColor: color.withValues(alpha: 0.7),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          padding: const EdgeInsets.all(6),
          minimumSize: const Size(32, 32),
        ),
      ),
    );
  }

  Widget _divider(Color color) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: color.withValues(alpha: 0.15),
    );
  }
}
