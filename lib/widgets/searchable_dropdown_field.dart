import 'package:flutter/material.dart';
import 'package:oruma_app/shared/widgets/app_feedback.dart';
import 'package:oruma_app/core/theme/app_design_system.dart';

class SearchableDropdownField<T> extends FormField<T> {
  SearchableDropdownField({
    super.key,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
    required this.decoration,
    this.itemSearchText,
    this.hintText,
    this.searchHintText = 'Search...',
    this.dialogTitle,
    this.emptyText = 'No matching options',
    this.style,
    this.clearable = false,
    this.clearLabel = 'Clear selection',
    this.onCreateOption,
    this.createOptionLabel,
    bool enabled = true,
    super.validator,
    super.onSaved,
    super.autovalidateMode,
  }) : super(
         initialValue: value,
         enabled: enabled && onChanged != null,
         builder: (state) =>
             (state as _SearchableDropdownFieldState<T>)._buildField(),
       );

  final T? value;
  final List<T> items;
  final String Function(T item) itemLabel;
  final String Function(T item)? itemSearchText;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final String? hintText;
  final String searchHintText;
  final String? dialogTitle;
  final String emptyText;
  final TextStyle? style;
  final bool clearable;
  final String clearLabel;
  final Future<T?> Function(String query)? onCreateOption;
  final String Function(String query)? createOptionLabel;

  @override
  FormFieldState<T> createState() => _SearchableDropdownFieldState<T>();
}

class _SearchableDropdownFieldState<T> extends FormFieldState<T> {
  @override
  SearchableDropdownField<T> get widget =>
      super.widget as SearchableDropdownField<T>;

  @override
  void didUpdateWidget(covariant SearchableDropdownField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      setValue(widget.value);
    }
  }

  Future<void> _openPicker() async {
    if (!widget.enabled || widget.onChanged == null) return;
    FocusScope.of(context).unfocus();
    final result = await showModalBottomSheet<_SearchableSelection<T>>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: pickerMotion(context),
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _SearchablePickerSheet<T>(
        title:
            widget.dialogTitle ??
            widget.decoration.labelText ??
            'Select option',
        items: widget.items,
        selectedValue: value,
        itemLabel: widget.itemLabel,
        itemSearchText: widget.itemSearchText,
        searchHintText: widget.searchHintText,
        emptyText: widget.emptyText,
        clearable: widget.clearable,
        clearLabel: widget.clearLabel,
        onCreateOption: widget.onCreateOption,
        createOptionLabel: widget.createOptionLabel,
      ),
    );
    if (!mounted || result == null) return;
    didChange(result.value);
    widget.onChanged?.call(result.value);
  }

  Widget _buildField() {
    final enabled = widget.enabled && widget.onChanged != null;
    final selected = value;
    final displayText = selected != null
        ? widget.itemLabel(selected)
        : (widget.hintText ??
              (widget.decoration.labelText == null ? 'Select' : null));
    final hasDisplayText = displayText != null && displayText.isNotEmpty;
    final baseStyle = widget.style ?? Theme.of(context).textTheme.bodyMedium;

    return InkWell(
      onTap: enabled ? _openPicker : null,
      borderRadius: AppRadius.md,
      child: InputDecorator(
        isEmpty: !hasDisplayText,
        decoration: widget.decoration.copyWith(
          enabled: enabled,
          errorText: errorText,
          hintText: null,
          suffixIcon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: enabled ? AppColors.textSecondary : AppColors.textMuted,
          ),
        ),
        child: hasDisplayText
            ? Text(
                displayText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: baseStyle?.copyWith(
                  color: selected == null
                      ? AppColors.textMuted
                      : baseStyle.color,
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

class _SearchableSelection<T> {
  const _SearchableSelection(this.value);

  final T? value;
}

class _SearchablePickerSheet<T> extends StatefulWidget {
  const _SearchablePickerSheet({
    required this.title,
    required this.items,
    required this.selectedValue,
    required this.itemLabel,
    required this.itemSearchText,
    required this.searchHintText,
    required this.emptyText,
    required this.clearable,
    required this.clearLabel,
    this.onCreateOption,
    this.createOptionLabel,
  });

  final String title;
  final List<T> items;
  final T? selectedValue;
  final String Function(T item) itemLabel;
  final String Function(T item)? itemSearchText;
  final String searchHintText;
  final String emptyText;
  final bool clearable;
  final String clearLabel;
  final Future<T?> Function(String query)? onCreateOption;
  final String Function(String query)? createOptionLabel;

  @override
  State<_SearchablePickerSheet<T>> createState() =>
      _SearchablePickerSheetState<T>();
}

class _SearchablePickerSheetState<T>
    extends State<_SearchablePickerSheet<T>> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _isCreating = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleCreateOption() async {
    final onCreate = widget.onCreateOption;
    if (onCreate == null || _isCreating) return;
    setState(() => _isCreating = true);
    try {
      final created = await onCreate(_query.trim());
      if (!mounted) return;
      if (created != null) {
        Navigator.pop(context, _SearchableSelection<T>(created));
      }
    } finally {
      if (mounted) {
        setState(() => _isCreating = false);
      }
    }
  }

  List<T> get _visibleItems {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.items;
    return widget.items.where((item) {
      final searchable =
          widget.itemSearchText?.call(item) ?? widget.itemLabel(item);
      return searchable.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visibleItems = _visibleItems;
    return FractionallySizedBox(
      heightFactor: 0.78,
      child: Material(
        color: AppColors.surfaceModal,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderStrong,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.xs,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 10,
                  ),
                  hintText: widget.searchHintText,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 38,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close, size: 18),
                        ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: visibleItems.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.emptyText,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (widget.onCreateOption != null) ...[
                              const SizedBox(height: AppSpacing.md),
                              FilledButton.icon(
                                onPressed: _isCreating
                                    ? null
                                    : _handleCreateOption,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                ),
                                icon: _isCreating
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.add, size: 18),
                                label: Text(
                                  widget.createOptionLabel?.call(
                                        _query.trim(),
                                      ) ??
                                      (_query.trim().isEmpty
                                          ? 'Create new'
                                          : 'Create "${_query.trim()}"'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      itemCount:
                          visibleItems.length +
                          (widget.clearable && _query.isEmpty ? 1 : 0),
                      itemBuilder: (context, index) {
                        final showClear = widget.clearable && _query.isEmpty;
                        if (showClear && index == 0) {
                          return ListTile(
                            dense: true,
                            visualDensity: const VisualDensity(
                              horizontal: 0,
                              vertical: -3,
                            ),
                            minVerticalPadding: 0,
                            minLeadingWidth: 20,
                            horizontalTitleGap: AppSpacing.sm,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: 2,
                            ),
                            leading: const Icon(Icons.clear, size: 18),
                            title: Text(
                              widget.clearLabel,
                              style: const TextStyle(fontSize: 14),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.sm,
                            ),
                            onTap: () => Navigator.pop(
                              context,
                              const _SearchableSelection(null),
                            ),
                          );
                        }
                        final item = visibleItems[showClear ? index - 1 : index];
                        final isSelected = item == widget.selectedValue;
                        return ListTile(
                          dense: true,
                          visualDensity: const VisualDensity(
                            horizontal: 0,
                            vertical: -3,
                          ),
                          minVerticalPadding: 0,
                          minLeadingWidth: 20,
                          horizontalTitleGap: AppSpacing.sm,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 2,
                          ),
                          leading: Icon(
                            isSelected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            size: 19,
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                          title: Text(
                            widget.itemLabel(item),
                            style: const TextStyle(fontSize: 14),
                          ),
                          selected: isSelected,
                          selectedColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.sm,
                          ),
                          onTap: () => Navigator.pop(
                            context,
                            _SearchableSelection<T>(item),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
