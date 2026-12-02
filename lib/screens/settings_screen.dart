import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import '../app_state.dart';
import '../models.dart';
import '../review.dart';
import '../shared_import_service.dart';
import '../theme.dart';
import '../widgets/color_panel.dart';
import '../widgets/common.dart';

enum _SettingsSection { general, flashcards, pencil, ai, privacy, about }

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state});
  final AppState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  _SettingsSection section = _SettingsSection.general;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 0),
      child: Column(
        children: [
          const PageHeader(
            title: 'Cài đặt',
            subtitle: 'Tùy chỉnh trải nghiệm viết, học và quyền riêng tư.',
          ),
          const SizedBox(height: 24),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 210,
                  child: ListView(
                    children: _SettingsSection.values
                        .map(
                          (value) => _SectionTile(
                            section: value,
                            selected: section == value,
                            onTap: () => setState(() => section = value),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 32),
                    child: _content(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _content() => switch (section) {
    _SettingsSection.general => _GeneralSettings(state: widget.state),
    _SettingsSection.flashcards => FlashcardSettingsPanel(state: widget.state),
    _SettingsSection.pencil => _PencilSettings(state: widget.state),
    _SettingsSection.ai => _AiSettings(state: widget.state),
    _SettingsSection.privacy => _PrivacySettings(state: widget.state),
    _SettingsSection.about => const _AboutSettings(),
  };
}

class _SectionTile extends StatelessWidget {
  const _SectionTile({
    required this.section,
    required this.selected,
    required this.onTap,
  });
  final _SettingsSection section;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (section) {
      _SettingsSection.general => (Icons.tune_rounded, 'Chung'),
      _SettingsSection.flashcards => (Icons.style_outlined, 'Flashcard'),
      _SettingsSection.pencil => (Icons.edit_outlined, 'Apple Pencil'),
      _SettingsSection.ai => (Icons.auto_awesome_outlined, 'AI'),
      _SettingsSection.privacy => (Icons.shield_outlined, 'Dữ liệu & riêng tư'),
      _SettingsSection.about => (Icons.info_outline_rounded, 'Giới thiệu'),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        selected: selected,
        selectedTileColor: const Color(0xffdce1ff),
        selectedColor: AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        leading: Icon(icon),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        onTap: onTap,
      ),
    );
  }
}

class FlashcardSettingsPanel extends StatelessWidget {
  const FlashcardSettingsPanel({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Flashcard', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        const Text(
          'Chọn thông tin xuất hiện trên mỗi mặt. Thay đổi được lưu cho các lần ôn sau.',
        ),
        const SizedBox(height: 18),
        _sideSettings(context, front: true),
        const SizedBox(height: 16),
        _sideSettings(context, front: false),
        const SizedBox(height: 12),
        Text(
          'Thẻ thiếu dữ liệu ở mặt trước hoặc mặt sau sẽ được báo và bỏ qua. Nếu chọn Kanji cho mặt trước, thẻ không có Kanji cũng được bỏ qua.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );

  Widget _sideSettings(BuildContext context, {required bool front}) {
    final selected = front
        ? state.flashcardFrontFields
        : state.flashcardBackFields;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            front ? 'Mặt trước' : 'Mặt sau',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            front
                ? 'Thông tin để tự nhớ trước khi lật thẻ.'
                : 'Thông tin bạn muốn xem sau khi lật thẻ.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final field in FlashcardField.values)
                FilterChip(
                  label: Text(field.label),
                  selected: selected.contains(field),
                  onSelected: selected.length == 1 && selected.contains(field)
                      ? null
                      : (value) {
                          final next = Set<FlashcardField>.of(selected);
                          if (value) {
                            next.add(field);
                          } else {
                            next.remove(field);
                          }
                          state.setFlashcardFields(front: front, fields: next);
                        },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GeneralSettings extends StatelessWidget {
  const _GeneralSettings({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Chung', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 18),
      SectionCard(
        child: Column(
          children: [
            const _SettingRow(
              icon: Icons.article_outlined,
              title: 'Giấy mặc định',
              subtitle: 'Ô vuông 5 mm',
              trailing: Icon(Icons.chevron_right),
            ),
            const Divider(),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.grid_4x4_rounded),
              title: Text(
                'Màu đường kẻ mặc định',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('Áp dụng cho vở tạo mới'),
            ),
            ColorPanel(
              color: state.paperLineColor,
              opacity: state.paperLineOpacity,
              minOpacity: .03,
              maxOpacity: .6,
              wheelSize: 170,
              onChanged: state.setPaperLine,
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.cloud_done_outlined),
              title: const Text(
                'Tự động lưu',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Lưu stroke vector ngay khi nhấc bút'),
              value: state.autoSave,
              onChanged: (value) {
                state.autoSave = value;
                state.saveGeneralSettings();
              },
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.notifications_none_rounded),
              title: const Text(
                'Thông báo nhanh',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Tắt các popup thông báo nhỏ ở cuối màn hình',
              ),
              value: state.showSnackbars,
              onChanged: state.setShowSnackbars,
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.school_outlined),
              title: const Text('Số từ mới mỗi ngày'),
              trailing: DropdownButton<int>(
                value: state.courseDailyWordGoal,
                items: [
                  for (final goal in AppState.courseDailyWordGoals)
                    DropdownMenuItem(value: goal, child: Text('$goal')),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  state.courseDailyWordGoal = value;
                  state.saveGeneralSettings();
                },
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.notifications_none_outlined),
              title: const Text('Nhắc học N2 khi mở app'),
              subtitle: const Text(
                'Lần mở app đầu tiên trong ngày, báo số thẻ cần ôn và mẫu ngữ pháp nên luyện lại',
              ),
              value: state.courseRecapReminder,
              onChanged: state.setCourseRecapReminder,
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hồ sơ hiển thị',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 14),
            TextFormField(
              initialValue: state.studentName,
              decoration: const InputDecoration(
                labelText: 'Tên học viên',
                hintText: 'Ví dụ: Eryk',
              ),
              onChanged: (value) => state.studentName = value,
              onEditingComplete: state.saveGeneralSettings,
            ),
            const SizedBox(height: 16),
            const _FieldLabel('TRÌNH ĐỘ HIỂN THỊ'),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const ['N5', 'N4', 'N3', 'N2', 'N1']
                  .map(
                    (value) => ButtonSegment(value: value, label: Text(value)),
                  )
                  .toList(),
              selected: {state.jlpt},
              onSelectionChanged: (value) {
                state.jlpt = value.first;
                state.saveGeneralSettings();
              },
            ),
          ],
        ),
      ),
    ],
  );
}

class _PencilSettings extends StatelessWidget {
  const _PencilSettings({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Apple Pencil', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 5),
      const Text(
        'Pencil để viết · Ngón tay để di chuyển và thu phóng',
        style: TextStyle(color: Colors.grey),
      ),
      const SizedBox(height: 18),
      SectionCard(
        child: Column(
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Viết bằng ngón tay',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Bật: một ngón viết, hai ngón di chuyển/thu phóng · Tắt: ngón tay di chuyển, Pencil viết',
              ),
              secondary: const Icon(Icons.gesture_rounded),
              value: state.drawWithFinger,
              onChanged: (value) {
                state.drawWithFinger = value;
                state.saveGeneralSettings();
              },
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Nét theo lực bút',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Độ dày thay đổi theo lực nhấn nếu thiết bị hỗ trợ',
              ),
              secondary: const Icon(Icons.line_weight_rounded),
              value: state.pressureEnabled,
              onChanged: (value) {
                state.pressureEnabled = value;
                state.saveGeneralSettings();
              },
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Double-tap đổi sang tẩy',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              secondary: const Icon(Icons.touch_app_outlined),
              value: state.doubleTapEraser,
              onChanged: (value) {
                state.doubleTapEraser = value;
                state.saveGeneralSettings();
              },
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Palm rejection',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Không tạo nét ngoài ý muốn khi đặt tay lên màn hình',
              ),
              secondary: const Icon(Icons.pan_tool_outlined),
              value: state.palmRejection,
              onChanged: (value) {
                state.palmRejection = value;
                state.saveGeneralSettings();
              },
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Tự về bút thư pháp',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Sau khi dùng công cụ khoanh vùng như AI, Tra từ hoặc Điểm yếu, tự chuyển về bút để viết tiếp',
              ),
              secondary: const Icon(Icons.edit_note_rounded),
              value: state.autoReturnToPenAfterAssistiveTool,
              onChanged: (value) {
                state.autoReturnToPenAfterAssistiveTool = value;
                state.saveGeneralSettings();
              },
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Tự về bút sau khi tẩy',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Nhấc bút khỏi màn hình sau khi tẩy thì tự chuyển lại về Bút',
              ),
              secondary: const Icon(Icons.auto_fix_off_outlined),
              value: state.returnToPenAfterEraser,
              onChanged: (value) {
                state.returnToPenAfterEraser = value;
                state.saveGeneralSettings();
              },
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Khu vực thử nét bút',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Container(
              height: 190,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xffdedbd3)),
              ),
              child: const Center(
                child: Text(
                  'Viết thử tại đây bằng Apple Pencil',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _AiSettings extends StatefulWidget {
  const _AiSettings({required this.state});
  final AppState state;
  @override
  State<_AiSettings> createState() => _AiSettingsState();
}

class _AiSettingsState extends State<_AiSettings> {
  late final TextEditingController keyController;
  bool reveal = false;
  bool replacing = false;
  bool testing = false;
  bool tested = false;
  bool applyingVercelPreset = false;
  AiModelSlot activeSlot = AiModelSlot.translate;
  String? error;
  String modelSearch = '';

  @override
  void initState() {
    super.initState();
    keyController = TextEditingController();
  }

  @override
  void dispose() {
    keyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final configured = widget.state.hasApiKey && !replacing;
    final provider = widget.state.aiProvider;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome, color: AppColors.explain),
            const SizedBox(width: 10),
            Text(
              'AI qua ${provider.label}',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.translate.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.privacy_tip_outlined, color: AppColors.translate),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Các công cụ AI chỉ xử lý vùng bạn chủ động khoanh. Khi tra từ trên Mazii, app gửi từ khóa tới Mazii.',
                  style: TextStyle(height: 1.45),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _FieldLabel('NHÀ CUNG CẤP AI'),
              const SizedBox(height: 8),
              SegmentedButton<AiProvider>(
                segments: const [
                  ButtonSegment(
                    value: AiProvider.openRouter,
                    icon: Icon(Icons.route_rounded),
                    label: Text('OpenRouter'),
                  ),
                  ButtonSegment(
                    value: AiProvider.gemini,
                    icon: Icon(Icons.auto_awesome_outlined),
                    label: Text('Gemini'),
                  ),
                  ButtonSegment(
                    value: AiProvider.vercel,
                    icon: Icon(Icons.cloud_outlined),
                    label: Text('Vercel AI Gateway'),
                  ),
                ],
                selected: {provider},
                onSelectionChanged: testing || applyingVercelPreset
                    ? null
                    : (values) async {
                        await widget.state.setAiProvider(values.first);
                        if (!mounted) return;
                        setState(() {
                          replacing = false;
                          tested = false;
                          error = null;
                          keyController.clear();
                        });
                      },
              ),
              const SizedBox(height: 6),
              Text(
                provider == AiProvider.gemini
                    ? '${provider.description}. Mặc định mọi chức năng dùng ${AppState.defaultGeminiModelName}.'
                    : provider.description,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
              const Divider(height: 28),
              _FieldLabel('${provider.label.toUpperCase()} API KEY'),
              const SizedBox(height: 8),
              if (configured)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.key_rounded),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          '••••••••••••••••',
                          style: TextStyle(fontSize: 18, letterSpacing: 2),
                        ),
                      ),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          color: AppColors.dictionary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      const Text(
                        'Đã lưu',
                        style: TextStyle(
                          color: AppColors.dictionary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => replacing = true),
                        child: const Text('Thay key'),
                      ),
                      TextButton(
                        onPressed: _deleteKey,
                        child: const Text('Xóa key'),
                      ),
                    ],
                  ),
                )
              else ...[
                TextField(
                  controller: keyController,
                  obscureText: !reveal,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(
                    hintText: provider.keyHint,
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => reveal = !reveal),
                      icon: Icon(
                        reveal
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Lấy API key tại ${provider.keyUrl}',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 12,
                  ),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(error!)),
                    ],
                  ),
                ),
              ],
              if (tested) ...[
                const SizedBox(height: 12),
                const Row(
                  children: [
                    Icon(Icons.check_circle, color: AppColors.dictionary),
                    SizedBox(width: 8),
                    Text(
                      'Kết nối thành công',
                      style: TextStyle(
                        color: AppColors.dictionary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: testing || applyingVercelPreset
                    ? null
                    : _testConnection,
                icon: testing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cable_rounded),
                label: Text(testing ? 'Đang kiểm tra...' : 'Kiểm tra kết nối'),
              ),
              const Divider(height: 34),
              const _FieldLabel('MODEL THEO CHỨC NĂNG'),
              const SizedBox(height: 6),
              Text(
                'Chọn riêng model để cân bằng chất lượng, tốc độ và chi phí.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (provider == AiProvider.vercel)
                    FilledButton.tonalIcon(
                      onPressed: testing || applyingVercelPreset
                          ? null
                          : _applyVercelFastPreset,
                      icon: const Icon(Icons.speed_rounded),
                      label: const Text('Dùng GPT-5.2 · Nhanh'),
                    ),
                  OutlinedButton.icon(
                    onPressed: applyingVercelPreset
                        ? null
                        : _showBulkModelDialog,
                    icon: const Icon(Icons.playlist_add_check_rounded),
                    label: const Text(
                      'Gán nhanh một model cho nhiều chức năng',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...AiModelSlot.values.map(
                (slot) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ModelAssignmentTile(
                    state: widget.state,
                    slot: slot,
                    enabled: configured || tested,
                    onOpen: () {
                      activeSlot = slot;
                      _showModelPicker(slot);
                    },
                    onManual: () {
                      activeSlot = slot;
                      _showManualModelDialog(slot);
                    },
                  ),
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: widget.state.useAiVision,
                onChanged: configured || tested
                    ? (value) =>
                          setState(() => widget.state.useAiVision = value)
                    : null,
                title: const Text('Dùng AI nhận diện ảnh'),
                subtitle: const Text(
                  'Tắt để dùng Apple Vision OCR trên iPad và không phát sinh phí.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cá nhân hóa lời giải',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 16),
              const _FieldLabel('TRÌNH ĐỘ JLPT'),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const ['N5', 'N4', 'N3', 'N2', 'N1']
                    .map(
                      (value) =>
                          ButtonSegment(value: value, label: Text(value)),
                    )
                    .toList(),
                selected: {widget.state.jlpt},
                onSelectionChanged: (value) =>
                    setState(() => widget.state.jlpt = value.first),
              ),
              const SizedBox(height: 18),
              DropdownButtonFormField<String>(
                initialValue: widget.state.explanationLanguage,
                decoration: const InputDecoration(
                  labelText: 'Ngôn ngữ giải thích',
                ),
                items: const ['Tiếng Việt', 'English', '日本語']
                    .map(
                      (value) =>
                          DropdownMenuItem(value: value, child: Text(value)),
                    )
                    .toList(),
                onChanged: (value) =>
                    widget.state.explanationLanguage = value ?? 'Tiếng Việt',
              ),
              const SizedBox(height: 18),
              const _FieldLabel('PHONG CÁCH DỊCH'),
              const SizedBox(height: 8),
              SegmentedButton<TranslationStyle>(
                segments: TranslationStyle.values
                    .map(
                      (value) =>
                          ButtonSegment(value: value, label: Text(value.label)),
                    )
                    .toList(),
                selected: {widget.state.translationStyle},
                onSelectionChanged: (values) => setState(
                  () => widget.state.translationStyle = values.first,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                widget.state.translationStyle.helper,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
              const SizedBox(height: 18),
              const _FieldLabel('MỨC SUY LUẬN AI'),
              const SizedBox(height: 8),
              SegmentedButton<AiReasoningEffort>(
                segments: AiReasoningEffort.values
                    .map(
                      (value) =>
                          ButtonSegment(value: value, label: Text(value.label)),
                    )
                    .toList(),
                selected: {widget.state.reasoningEffort},
                onSelectionChanged: (values) async {
                  await widget.state.setReasoningEffort(values.first);
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: 7),
              Text(
                '${widget.state.reasoningEffort.helper} Chỉ áp dụng cho model có reasoning; model khác tự bỏ qua.',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
              ),
              const Divider(height: 30),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: widget.state.showOcrInAiResults,
                onChanged: (value) =>
                    setState(() => widget.state.showOcrInAiResults = value),
                title: const Text('Hiện nội dung OCR trong kết quả'),
                subtitle: const Text(
                  'Mặc định chỉ hiện bản dịch/lời giải; cảnh báo phục dựng vẫn luôn hiện.',
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: widget.state.weaknessHighlightMode,
                onChanged: (value) =>
                    setState(() => widget.state.weaknessHighlightMode = value),
                title: const Text('Điểm yếu: tự tô cụm cần học trên OCR'),
                subtitle: const Text(
                  'AI chỉ tạo điểm yếu cho phần đã tô, nhanh và ít token hơn. Tắt để AI tự tìm toàn bộ vùng khoanh.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(
              child: Text(
                '🔒 Key được lưu an toàn trên thiết bị, không xuất hiện trong notebook hoặc analytics.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Lưu cài đặt'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _testConnection() async {
    final key = (widget.state.hasApiKey && !replacing)
        ? widget.state.apiKey
        : keyController.text.trim();
    if (key.isEmpty) {
      setState(() => error = 'Hãy nhập API key trước khi kiểm tra.');
      return;
    }
    setState(() {
      testing = true;
      error = null;
      tested = false;
    });
    try {
      await widget.state.aiService.testConnection(key);
      final models = await widget.state.aiService.listModels(key);
      if (!mounted) return;
      widget.state.availableModels = models;
      if (models.isNotEmpty) {
        final preferred = models.first;
        final visionPreferred =
            models.where((model) => model.vision).firstOrNull ?? preferred;
        for (final slot in AiModelSlot.values) {
          if ((widget.state.modelIds[slot] ?? '').isEmpty) {
            widget.state.setModelFor(
              slot,
              slot == AiModelSlot.vision ? visionPreferred : preferred,
            );
          }
        }
      }
      widget.state.availableModels = [
        ...models,
        ...widget.state.savedModels.where(
          (saved) => !models.any((model) => model.id == saved.id),
        ),
      ];
      setState(() => tested = true);
    } catch (exception) {
      if (mounted) setState(() => error = _friendlyError(exception));
    } finally {
      if (mounted) setState(() => testing = false);
    }
  }

  String _friendlyError(Object exception) {
    final text = exception.toString();
    if (text.contains('401')) return 'API key không hợp lệ.';
    if (text.contains('SocketException')) {
      return 'Không thể kết nối. Hãy kiểm tra mạng.';
    }
    return 'Không thể kết nối. Hãy kiểm tra API key hoặc mạng.';
  }

  Future<void> _save() async {
    final key = replacing || !widget.state.hasApiKey
        ? keyController.text.trim()
        : widget.state.apiKey;
    if (key.isEmpty) {
      setState(() => error = 'API key chưa được nhập.');
      return;
    }
    if (widget.state.modelIds.values.every((id) => id.isEmpty) &&
        widget.state.selectedModelId.isEmpty) {
      setState(() => error = 'Hãy kiểm tra kết nối và chọn ít nhất một model.');
      return;
    }
    await widget.state.saveAiSettings(key: key);
    if (!mounted) return;
    setState(() {
      replacing = false;
      tested = true;
      error = null;
      keyController.clear();
    });
    showAppSnack(context, 'Đã lưu cài đặt AI');
  }

  Future<void> _deleteKey() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa API key?'),
        content: const Text(
          'Các công cụ AI sẽ tạm dừng. Notebook, Bút, Highlight, PDF và Tra từ vẫn hoạt động bình thường.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Xóa key'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await widget.state.deleteApiKey();
      if (mounted) {
        setState(() {
          tested = false;
          replacing = false;
        });
      }
    }
  }

  Future<void> _showModelPicker(AiModelSlot slot) async {
    if (widget.state.availableModels.isEmpty) {
      setState(() => error = 'Bấm “Kiểm tra kết nối” để tải danh sách model.');
      return;
    }
    var visionOnly = slot == AiModelSlot.vision;
    var freeOnly = false;
    modelSearch = '';
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final models = widget.state.availableModels
              .where(
                (model) =>
                    (model.name.toLowerCase().contains(
                          modelSearch.toLowerCase(),
                        ) ||
                        model.id.toLowerCase().contains(
                          modelSearch.toLowerCase(),
                        )) &&
                    (!visionOnly || model.vision) &&
                    (!freeOnly || model.free),
              )
              .toList();
          return Dialog(
            child: SizedBox(
              width: 660,
              height: 620,
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Chọn model ${widget.state.aiProvider.label}',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      onChanged: (value) =>
                          setDialogState(() => modelSearch = value),
                      decoration: const InputDecoration(
                        hintText: 'Tìm model...',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilterChip(
                          label: const Text('Có hỗ trợ ảnh'),
                          selected: visionOnly,
                          onSelected: (value) =>
                              setDialogState(() => visionOnly = value),
                        ),
                        FilterChip(
                          label: const Text('Miễn phí'),
                          selected: freeOnly,
                          onSelected: (value) =>
                              setDialogState(() => freeOnly = value),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView.separated(
                        itemCount: models.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, index) {
                          final model = models[index];
                          final selected =
                              model.id == widget.state.modelIds[slot];
                          return ListTile(
                            selected: selected,
                            selectedTileColor: const Color(0xffdce1ff),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            title: Text(
                              model.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${model.id}\nContext ${(model.contextLength / 1000).round()}K',
                            ),
                            isThreeLine: true,
                            trailing: Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (model.vision)
                                  const Chip(label: Text('Vision')),
                                if (model.free) const Chip(label: Text('Free')),
                                if (selected)
                                  const Icon(
                                    Icons.check_circle,
                                    color: AppColors.primary,
                                  ),
                              ],
                            ),
                            onTap: () {
                              setState(
                                () => widget.state.setModelFor(slot, model),
                              );
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _applyVercelFastPreset() async {
    final state = widget.state;
    setState(() => applyingVercelPreset = true);
    try {
      state.setModelForSlots(AiModelSlot.values, AppState.vercelFastModel);
      await state.setReasoningEffort(AiReasoningEffort.low);
      await state.saveAiSettings(key: '');
      if (mounted) {
        showAppSnack(
          context,
          'Đã gán GPT-5.2 cho 6 chức năng và chọn mức Nhanh',
        );
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Chưa lưu được cấu hình Vercel. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => applyingVercelPreset = false);
    }
  }

  Future<void> _showBulkModelDialog() async {
    final idController = TextEditingController();
    final nameController = TextEditingController();
    final selectedSlots = <AiModelSlot>{
      AiModelSlot.translate,
      AiModelSlot.explain,
      AiModelSlot.solve,
      AiModelSlot.weakness,
      AiModelSlot.dictionary,
    };
    final models = <OpenRouterModel>[
      ...widget.state.availableModels,
      ...widget.state.savedModels.where(
        (saved) => !widget.state.availableModels.any(
          (available) => available.id == saved.id,
        ),
      ),
    ];
    OpenRouterModel? selectedModel;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Gán nhanh model'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (models.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Chọn model đã tải hoặc đã lưu',
                      ),
                      items: models
                          .map(
                            (model) => DropdownMenuItem(
                              value: model.id,
                              child: Text(
                                model.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (id) {
                        final model = models
                            .where((item) => item.id == id)
                            .firstOrNull;
                        if (model == null) return;
                        selectedModel = model;
                        idController.text = model.id;
                        nameController.text = model.name;
                        setDialogState(() {});
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: idController,
                    autofocus: models.isEmpty,
                    decoration: const InputDecoration(
                      labelText: 'Model ID',
                      hintText: 'google/gemini-2.0-flash-001',
                    ),
                    onChanged: (_) => setDialogState(() {
                      selectedModel = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Tên hiển thị (tùy chọn)',
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Dùng model này cho:',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  ...AiModelSlot.values.map(
                    (slot) => CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: selectedSlots.contains(slot),
                      secondary: Icon(_slotIcon(slot), color: _slotColor(slot)),
                      title: Text(slot.label),
                      subtitle: Text(slot.helper),
                      onChanged: (checked) => setDialogState(() {
                        if (checked == true) {
                          selectedSlots.add(slot);
                        } else {
                          selectedSlots.remove(slot);
                        }
                      }),
                    ),
                  ),
                  if (selectedSlots.contains(AiModelSlot.vision) &&
                      selectedModel?.vision == false)
                    Text(
                      'Model đã chọn chưa được đánh dấu hỗ trợ ảnh. Hãy kiểm tra khả năng Vision của model.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton.icon(
              onPressed:
                  idController.text.trim().isEmpty || selectedSlots.isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              icon: const Icon(Icons.done_all_rounded),
              label: Text('Gán cho ${selectedSlots.length} chức năng'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true) {
      final id = idController.text.trim();
      final model = selectedModel?.id == id
          ? selectedModel!
          : OpenRouterModel(
              id: id,
              name: nameController.text.trim().isEmpty
                  ? id
                  : nameController.text.trim(),
              contextLength: 0,
              vision: selectedSlots.contains(AiModelSlot.vision),
              free: id.endsWith(':free'),
            );
      widget.state.setModelForSlots(selectedSlots, model);
      await widget.state.saveAiSettings(key: '');
      if (mounted) {
        setState(() {});
        showAppSnack(
          context,
          'Đã gán ${model.name} cho ${selectedSlots.length} chức năng',
        );
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    idController.dispose();
    nameController.dispose();
  }

  Future<void> _showManualModelDialog(AiModelSlot slot) async {
    final controller = TextEditingController();
    final nameController = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Nhập model · ${slot.label}'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Model ID',
                  hintText: 'google/gemini-2.0-flash-001',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Tên hiển thị (tùy chọn)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, controller.text.trim().isNotEmpty),
            child: const Text('Lưu model'),
          ),
        ],
      ),
    );
    if (saved == true) {
      final id = controller.text.trim();
      final model = OpenRouterModel(
        id: id,
        name: nameController.text.trim().isEmpty
            ? id
            : nameController.text.trim(),
        contextLength: 0,
        vision: slot == AiModelSlot.vision,
        free: id.endsWith(':free'),
      );
      widget.state.setModelFor(slot, model);
      await widget.state.saveAiSettings(key: '');
      if (mounted) setState(() {});
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    nameController.dispose();
  }
}

class _ModelAssignmentTile extends StatelessWidget {
  const _ModelAssignmentTile({
    required this.state,
    required this.slot,
    required this.enabled,
    required this.onOpen,
    required this.onManual,
  });
  final AppState state;
  final AiModelSlot slot;
  final bool enabled;
  final VoidCallback onOpen;
  final VoidCallback onManual;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: enabled ? onOpen : null,
    borderRadius: BorderRadius.circular(14),
    child: Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: enabled
            ? Theme.of(context).colorScheme.surfaceContainerLow
            : Theme.of(context).disabledColor.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            _slotIcon(slot),
            color: enabled ? _slotColor(slot) : Colors.grey,
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 118,
            child: Text(
              slot.label,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: (state.modelIds[slot] ?? '').isEmpty
                ? const Text(
                    'Chọn model...',
                    style: TextStyle(color: Colors.grey),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.modelNameFor(slot).isEmpty
                            ? state.modelIds[slot]!
                            : state.modelNameFor(slot),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        state.modelIds[slot]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
          ),
          if ((state.modelIds[slot] ?? '').isNotEmpty)
            const Icon(
              Icons.check_circle,
              color: AppColors.dictionary,
              size: 19,
            ),
          IconButton(
            tooltip: 'Nhập model ID',
            onPressed: enabled ? onManual : null,
            icon: const Icon(Icons.edit_outlined, size: 19),
          ),
          const Icon(Icons.expand_more),
        ],
      ),
    ),
  );
}

IconData _slotIcon(AiModelSlot slot) => switch (slot) {
  AiModelSlot.vision => Icons.document_scanner_outlined,
  AiModelSlot.translate => Icons.translate_rounded,
  AiModelSlot.explain => Icons.auto_awesome_outlined,
  AiModelSlot.solve => Icons.fact_check_outlined,
  AiModelSlot.weakness => Icons.bookmark_add_outlined,
  AiModelSlot.dictionary => Icons.auto_stories_outlined,
};

Color _slotColor(AiModelSlot slot) => switch (slot) {
  AiModelSlot.vision => AppColors.dictionary,
  AiModelSlot.translate => AppColors.translate,
  AiModelSlot.explain => AppColors.explain,
  AiModelSlot.solve => AppColors.primary,
  AiModelSlot.weakness => AppColors.weakness,
  AiModelSlot.dictionary => AppColors.translate,
};

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Icon(icon),
        const SizedBox(width: 15),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                subtitle,
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
        ),
        trailing,
      ],
    ),
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.value);
  final String value;
  @override
  Widget build(BuildContext context) => Text(
    value,
    style: const TextStyle(
      fontSize: 11,
      letterSpacing: .8,
      fontWeight: FontWeight.w800,
      color: Colors.grey,
    ),
  );
}

class _PrivacySettings extends StatelessWidget {
  const _PrivacySettings({required this.state});
  final AppState state;

  Future<void> _export(BuildContext context) async {
    try {
      final file = await state.exportBackupSnapshot();
      if (context.mounted) {
        showAppSnack(context, 'Đã tạo backup: ${file.uri.pathSegments.last}');
      }
    } catch (_) {
      if (context.mounted) {
        showAppSnack(
          context,
          state.lastBackupError ??
              'Không thể tạo backup. Dữ liệu hiện tại vẫn được giữ nguyên.',
        );
      }
    }
  }

  Future<void> _import(BuildContext context) async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['noteeryk', 'json'],
    );
    final path = result.isEmpty ? null : result.single.path;
    if (path == null) return;
    final restored = await state.importBackupFile(path);
    if (!context.mounted) return;
    showAppSnack(
      context,
      restored
          ? 'Đã khôi phục dữ liệu Note Eryk'
          : state.lastBackupError ?? 'File backup không hợp lệ',
    );
  }

  Future<void> _cleanupStorage(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Dọn dung lượng thừa?'),
        content: const Text(
          'Note Eryk sẽ chuyển PDF sang chế độ dùng PDF gốc, xóa ảnh trang đã tạo trước đó, tạo một backup mới gọn hơn và dọn các bản sao cũ. Chất lượng PDF và nét viết được giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Dọn ngay'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final result = await state.cleanupUnusedStorage();
      if (!context.mounted) return;
      final megabytes = result.bytes / (1024 * 1024);
      showAppSnack(
        context,
        result.files == 0
            ? 'Không có dung lượng thừa cần dọn'
            : 'Đã dọn ${result.files} tệp · ${megabytes.toStringAsFixed(1)} MB',
      );
    } catch (error) {
      if (context.mounted) {
        showAppSnack(context, 'Không thể dọn dung lượng: $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Dữ liệu & quyền riêng tư',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 18),
      SectionCard(
        child: Column(
          children: [
            _SettingRow(
              icon: Icons.phonelink_lock_outlined,
              title: 'Dữ liệu vở',
              subtitle: 'Lưu cục bộ trên thiết bị',
              trailing: Icon(Icons.check_circle, color: AppColors.dictionary),
            ),
            Divider(),
            _SettingRow(
              icon: Icons.crop_free_rounded,
              title: 'Vùng gửi tới AI',
              subtitle: 'Chỉ vùng bạn chủ động khoanh',
              trailing: Icon(Icons.check_circle, color: AppColors.dictionary),
            ),
            Divider(),
            _SettingRow(
              icon: Icons.menu_book_outlined,
              title: 'Tra từ',
              subtitle: 'Tra trên Mazii, không cần API key AI',
              trailing: Icon(Icons.check_circle, color: AppColors.dictionary),
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.backup_outlined),
              title: const Text(
                'Sao lưu tự động',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: const Text(
                'Tự lưu thay đổi; backup là một tệp .noteeryk duy nhất',
              ),
              trailing: Wrap(
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: 'Tạo backup ngay',
                    icon: const Icon(Icons.download_outlined),
                    onPressed: () => _export(context),
                  ),
                  IconButton(
                    tooltip: 'Khôi phục backup',
                    icon: const Icon(Icons.upload_file_outlined),
                    onPressed: () => _import(context),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text(
                'Dọn dung lượng thừa',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: const Text(
                'Dùng PDF gốc, không lưu ảnh của mọi trang trên ổ đĩa',
              ),
              trailing: IconButton(
                tooltip: 'Dọn dung lượng thừa',
                icon: const Icon(Icons.auto_delete_outlined),
                onPressed: () => _cleanupStorage(context),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _AboutSettings extends StatelessWidget {
  const _AboutSettings();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Giới thiệu', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 18),
      SectionCard(
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
                width: 72,
                height: 72,
                cacheWidth: 216,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Note Eryk',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 5),
            const Text('Notebook trước, AI sau.'),
            const SizedBox(height: 14),
            const Text('Phiên bản 1.0.0', style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
      const SizedBox(height: 18),
      SectionCard(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.bug_report_outlined),
          title: const Text(
            'Nhật ký Share Extension',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: const Text(
            'Xem bước cuối cùng trước khi popup Share bị đóng hoặc crash.',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _showShareDiagnostics(context),
        ),
      ),
    ],
  );
}

Future<void> _showShareDiagnostics(BuildContext context) async {
  final service = SharedImportService();
  final diagnostics = await service.diagnostics();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Nhật ký Share Extension'),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: SelectableText(
            diagnostics.trim().isEmpty
                ? 'Chưa có nhật ký. Hãy thử Share một PDF/ảnh rồi mở lại mục này.'
                : diagnostics,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: diagnostics.trim().isEmpty
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: diagnostics));
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
          child: const Text('Sao chép log'),
        ),
        TextButton(
          onPressed: () async {
            await service.clearDiagnostics();
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          child: const Text('Xóa log'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );
}
