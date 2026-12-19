import '../../core/theme/app_text_styles.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../shared/models/note_model.dart';
import '../../shared/widgets/note_card.dart';
import '../../shared/widgets/category_chip.dart';
import '../../shared/widgets/empty_state.dart';
import 'notes_provider.dart';
import 'note_editor_screen.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _searchController = TextEditingController();
  final GlobalKey _gridKey = GlobalKey();
  final ValueNotifier<bool> _hasSearchText = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotesProvider>().initialize();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _hasSearchText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Selector<
      NotesProvider,
      ({bool isLoading, List<NoteModel> filteredNotes})
    >(
      selector: (_, provider) => (
        isLoading: provider.state.isLoading,
        filteredNotes: provider.state.filteredNotes,
      ),
      builder: (context, data, _) {
        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Notes',
                        style: AppTextStyles.googleSans(
                          fontSize: AppTextStyles.pageTitleSize(context),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildSearchBar(),
                      const SizedBox(height: 12),
                      _buildCategoryChips(),
                    ],
                  ),
                ),
                Expanded(child: _buildNotesArea(data)),
              ],
            ),
          ),
          floatingActionButton:
              (!data.isLoading && data.filteredNotes.isNotEmpty)
              ? FloatingActionButton(
                  onPressed: () => _navigateToEditor(context),
                  child: const Icon(Icons.add_rounded),
                )
              : null,
        );
      },
    );
  }

  Widget _buildNotesArea(
    ({bool isLoading, List<NoteModel> filteredNotes}) data,
  ) {
    if (data.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final notes = data.filteredNotes;
    if (notes.isEmpty) {
      return EmptyState(
        icon: Icons.note_alt_rounded,
        title: 'No notes yet',
        subtitle: 'Create your first note to get started',
        actionText: 'Add Note',
        onAction: () => _navigateToEditor(context),
      );
    }
    return _MasonryGrid(
      key: _gridKey,
      notes: notes,
      onTap: (note) => _navigateToEditor(context, note: note),
    );
  }

  Widget _buildSearchBar() {
    return ValueListenableBuilder<bool>(
      valueListenable: _hasSearchText,
      builder: (context, hasText, _) {
        return TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search notes...',
            prefixIcon: const Icon(Icons.search_rounded, size: 22),
            suffixIcon: hasText
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 20),
                    onPressed: () {
                      _searchController.clear();
                      _hasSearchText.value = false;
                      context.read<NotesProvider>().updateSearch('');
                    },
                  )
                : null,
          ),
          onChanged: (value) {
            _hasSearchText.value = value.isNotEmpty;
            context.read<NotesProvider>().updateSearch(value);
          },
        );
      },
    );
  }

  Widget _buildCategoryChips() {
    return Selector<
      NotesProvider,
      ({List<dynamic> categories, String? selectedCategoryId})
    >(
      selector: (_, provider) => (
        categories: provider.state.categories,
        selectedCategoryId: provider.state.selectedCategoryId,
      ),
      builder: (context, data, _) {
        final provider = context.read<NotesProvider>();
        return SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: CategoryChip(
                  label: 'All',
                  isSelected: data.selectedCategoryId == null,
                  onTap: () => provider.selectCategory(null),
                ),
              ),
              ...data.categories.asMap().entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: CategoryChip(
                    label: entry.value.name,
                    colorIndex: entry.value.colorIndex,
                    isSelected: data.selectedCategoryId == entry.value.id,
                    onTap: () => provider.selectCategory(entry.value.id),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  void _navigateToEditor(BuildContext context, {NoteModel? note}) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => NoteEditorScreen(note: note)),
    );
  }
}

class _MasonryGrid extends StatelessWidget {
  final List<NoteModel> notes;
  final ValueChanged<NoteModel> onTap;

  const _MasonryGrid({super.key, required this.notes, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count =
            constraints.maxWidth < 340 ||
                MediaQuery.textScalerOf(context).scale(14) > 21
            ? 1
            : 2;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(15, 0, 15, 96),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var col = 0; col < count; col++)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = col; i < notes.length; i += count)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(5, 0, 5, 10),
                          child: NoteCard(
                            note: notes[i],
                            onTap: () => onTap(notes[i]),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
