import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/alarm_service.dart';
import '../core/localization.dart';
import '../core/theme.dart';
import '../router.dart';
import '../widgets/content_card.dart';
import '../widgets/page_layout.dart';

const _kRemindersStorageKey = 'momucoo_reminders_v2';

class _SavedReminder {
  const _SavedReminder({
    required this.id,
    required this.text,
    required this.hour,
    required this.minute,
    required this.enabled,
  });

  final int id;
  final String text;
  final int hour;
  final int minute;
  final bool enabled;

  _SavedReminder copyWith({bool? enabled}) => _SavedReminder(
    id: id,
    text: text,
    hour: hour,
    minute: minute,
    enabled: enabled ?? this.enabled,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'hour': hour,
    'minute': minute,
    'enabled': enabled,
  };

  static _SavedReminder fromJson(Map<String, dynamic> m) => _SavedReminder(
    id: (m['id'] as num).toInt(),
    text: (m['text'] ?? '').toString(),
    hour: (m['hour'] as num?)?.toInt() ?? 17,
    minute: (m['minute'] as num?)?.toInt() ?? 0,
    enabled: m['enabled'] as bool? ?? true,
  );

  String format12h(BuildContext context) =>
      TimeOfDay(hour: hour, minute: minute).format(context);
}

List<_SavedReminder> _defaultReminders() => const [
  _SavedReminder(
    id: 2001,
    text: 'Take iron supplement',
    hour: 17,
    minute: 0,
    enabled: true,
  ),
  _SavedReminder(
    id: 2002,
    text: 'Drink a glass of water',
    hour: 11,
    minute: 0,
    enabled: true,
  ),
  _SavedReminder(
    id: 2003,
    text: 'Prepare for doctor consultation',
    hour: 9,
    minute: 0,
    enabled: false,
  ),
];

/// Fully localized Reminders screen backed by real Android AlarmClock + Sound + Voice TTS.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});
  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  List<_SavedReminder> _items = _defaultReminders();
  final _textCtrl = TextEditingController();
  TimeOfDay _selectedTime = const TimeOfDay(hour: 17, minute: 0);
  OverlayEntry? _bannerEntry;

  @override
  void initState() {
    super.initState();
    _initReminders();
  }

  @override
  void dispose() {
    _removeBanner();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _initReminders() async {
    await AlarmService.requestPermissions();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRemindersStorageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        final loaded = decoded
            .map(
              (e) =>
                  _SavedReminder.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
        if (mounted) {
          setState(() => _items = loaded);
        }
        return;
      } catch (_) {}
    }
    // First run: save defaults & schedule active ones
    await _persist();
    for (final item in _items) {
      if (item.enabled) {
        await _scheduleNative(item);
      }
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kRemindersStorageKey,
      jsonEncode(_items.map((e) => e.toJson()).toList()),
    );
  }

  String _getLocalizedTaskText(String raw, String Function(String) L) {
    final lower = raw.toLowerCase();
    if (lower == 'take iron supplement') return L('rem_take_iron');
    if (lower == 'drink a glass of water') return L('rem_drink_water');
    if (lower == 'prepare for doctor consultation') {
      return L('rem_doctor_consult');
    }
    return raw;
  }

  String _buildSpokenMessage(String taskText, String Function(String) L) {
    final display = _getLocalizedTaskText(taskText, L);
    return '${L('you_should')} $display';
  }

  Future<DateTime?> _scheduleNative(_SavedReminder item) async {
    final L = LocalizationService.tr;
    final displayText = _getLocalizedTaskText(item.text, L);
    return AlarmService.scheduleDailyAlarm(
      id: item.id,
      title: '⏰ $displayText',
      body: '${L('you_should')}: $displayText',
      hour: item.hour,
      minute: item.minute,
    );
  }

  void _removeBanner() {
    _bannerEntry?.remove();
    _bannerEntry = null;
  }

  /// Instagram / iOS style sliding top push banner inside the app.
  void _showTopPopup(
    String title,
    String body, {
    String timeLabel = 'now',
    bool showStop = false,
  }) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    _removeBanner();

    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _InstagramTopBanner(
        title: title,
        body: body,
        timeLabel: timeLabel,
        showStop: showStop,
        onStop: () {
          AlarmService.stopAlarm();
          _removeBanner();
        },
        onDismiss: () {
          if (_bannerEntry == entry) _removeBanner();
        },
      ),
    );
    _bannerEntry = entry;
    overlay.insert(entry);
  }

  Future<void> _toggle(int i) async {
    final updated = _items[i].copyWith(enabled: !_items[i].enabled);
    setState(() => _items[i] = updated);
    await _persist();

    final L = LocalizationService.tr;
    final displayText = _getLocalizedTaskText(updated.text, L);
    if (updated.enabled) {
      await AlarmService.requestPermissions();
      final next = await _scheduleNative(updated);
      if (!mounted) return;
      final countdown = next != null
          ? ' (${AlarmService.formatCountdown(next)})'
          : '';
      final timeLabel = updated.format12h(context);
      _showTopPopup(
        '⏰ ${L('reminder_set')} ($timeLabel)',
        '${L('you_should')}: $displayText$countdown',
        timeLabel: timeLabel,
      );
    } else {
      await AlarmService.cancelAlarm(updated.id);
      _showTopPopup(L('alarm_off'), displayText);
    }
  }

  Future<void> _delete(int i) async {
    final removed = _items[i];
    setState(() => _items.removeAt(i));
    await _persist();
    await AlarmService.cancelAlarm(removed.id);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      initialEntryMode: TimePickerEntryMode.dial,
      builder: (BuildContext context, Widget? child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: Theme(
            data: Theme.of(context).copyWith(
              colorScheme: const ColorScheme.light(
                primary: AppColors.primary,
                onPrimary: Colors.white,
                surface: Color(0xFF0D0D0D),
                onSurface: AppColors.ink,
              ),
            ),
            child: child ?? const SizedBox(),
          ),
        );
      },
    );
    if (picked != null) setState(() => _selectedTime = picked);
  }

  Widget _quickTimeChip(String label, TimeOfDay time, String emoji) {
    final isSelected =
        _selectedTime.hour == time.hour && _selectedTime.minute == time.minute;
    return ChoiceChip(
      avatar: Text(emoji, style: const TextStyle(fontSize: 12)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      selected: isSelected,
      selectedColor: AppColors.primary.withValues(alpha: 0.18),
      backgroundColor: const Color(0xFF1A1A1A),
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.border,
      ),
      onSelected: (_) {
        HapticFeedback.selectionClick();
        setState(() => _selectedTime = time);
      },
    );
  }

  Future<void> _addReminder() async {
    final text = _textCtrl.text.trim();
    final L = LocalizationService.tr;
    if (text.isEmpty) {
      _showTopPopup(L('add_new_reminder'), L('reminder_placeholder'));
      return;
    }

    await AlarmService.requestPermissions();

    // Generate unique 31-bit Android PendingIntent request code
    final id = DateTime.now().millisecondsSinceEpoch & 0x3FFFFFFF;
    final newItem = _SavedReminder(
      id: id,
      text: text,
      hour: _selectedTime.hour,
      minute: _selectedTime.minute,
      enabled: true,
    );

    setState(() {
      _items.insert(0, newItem);
      _textCtrl.clear();
    });
    await _persist();

    final scheduledAt = await _scheduleNative(newItem);
    if (!mounted) return;
    final timeStr = newItem.format12h(context);
    final countdown = scheduledAt != null
        ? ' (${AlarmService.formatCountdown(scheduledAt)})'
        : '';

    _showTopPopup(
      '⏰ ${L('reminder_set')} ($timeStr)',
      '${L('you_should')}: $text$countdown',
      timeLabel: timeStr,
    );
  }

  Future<void> _testAlarmNow({
    String? customTitle,
    String? customBody,
    int id = 9999,
  }) async {
    final L = LocalizationService.tr;
    await AlarmService.requestPermissions();
    final title = customTitle ?? '⏰ ${L('reminder_test_title')}';
    final body = customBody ?? L('reminder_test_body');

    await AlarmService.triggerNow(id: id, title: title, body: body);
    _showTopPopup(title, body, timeLabel: 'now', showStop: true);
  }

  Future<void> _testAlarmIn10Seconds() async {
    final L = LocalizationService.tr;
    await AlarmService.requestPermissions();
    final text = _textCtrl.text.trim().isNotEmpty
        ? _textCtrl.text.trim()
        : L('rem_take_iron');
    final body = '${L('you_should')}: $text';

    final target = await AlarmService.scheduleInSeconds(
      id: 8888,
      title: '⏰ $text',
      body: body,
      seconds: 10,
    );
    if (!mounted) return;
    final timeStr = target != null
        ? TimeOfDay(hour: target.hour, minute: target.minute).format(context)
        : '10s';

    _showTopPopup(
      '⏳ ${L('test_in_10s')}',
      '$body (in 10s)',
      timeLabel: timeStr,
      showStop: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: LocalizationService.currentLanguage,
      builder: (context, _, _) {
        final L = LocalizationService.tr;
        return PageLayout(
          title: L('daily_care_reminders'),
          eyebrow: L('daily_care_eyebrow'),
          activePath: Routes.reminders,
          description: L('reminders_desc'),
          children: [
            // Alarm Status & Instant Test Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.peachBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D0D0D),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.alarm_on_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              L('live_notifications'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              L('alarm_rings_note'),
                              style: const TextStyle(
                                color: AppColors.inkSoft,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _testAlarmNow(),
                          icon: const Icon(
                            Icons.notifications_active,
                            size: 16,
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          label: Text(
                            L('test_alert'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _testAlarmIn10Seconds,
                          icon: const Icon(Icons.timer_outlined, size: 16),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          label: Text(
                            L('test_in_10s'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: () {
                        AlarmService.stopAlarm();
                        _removeBanner();
                      },
                      icon: const Icon(Icons.volume_off_rounded, size: 16),
                      label: Text(
                        L('stop_alarm'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Add New Reminder
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0D0D0D),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    L('add_new_reminder'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _textCtrl,
                    decoration: InputDecoration(
                      hintText: L('reminder_placeholder'),
                      filled: true,
                      fillColor: AppColors.peachBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Quick Time Preset Chips (includes 05:00 PM)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _quickTimeChip(
                          '08:00 AM',
                          const TimeOfDay(hour: 8, minute: 0),
                          '🌅',
                        ),
                        const SizedBox(width: 6),
                        _quickTimeChip(
                          '11:00 AM',
                          const TimeOfDay(hour: 11, minute: 0),
                          '💧',
                        ),
                        const SizedBox(width: 6),
                        _quickTimeChip(
                          '02:00 PM',
                          const TimeOfDay(hour: 14, minute: 0),
                          '🍱',
                        ),
                        const SizedBox(width: 6),
                        _quickTimeChip(
                          '05:00 PM',
                          const TimeOfDay(hour: 17, minute: 0),
                          '💊',
                        ),
                        const SizedBox(width: 6),
                        _quickTimeChip(
                          '06:00 PM',
                          const TimeOfDay(hour: 18, minute: 0),
                          '💊',
                        ),
                        const SizedBox(width: 6),
                        _quickTimeChip(
                          '09:00 PM',
                          const TimeOfDay(hour: 21, minute: 0),
                          '🌙',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickTime,
                          icon: const Icon(Icons.access_time, size: 16),
                          label: Text(
                            '${L('time')}: ${_selectedTime.format(context)}',
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: _addReminder,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(L('add_and_set')),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Reminders List
            ContentCard(
              kicker: L('scheduled_tasks'),
              title: L('your_care_schedule'),
              child: Column(
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: _items[i].enabled
                            ? AppColors.successBg
                            : const Color(0xFF0D0D0D),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _items[i].enabled
                              ? AppColors.success
                              : AppColors.border,
                          width: 1.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Switch(
                              value: _items[i].enabled,
                              activeThumbColor: AppColors.success,
                              onChanged: (_) => _toggle(i),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _getLocalizedTaskText(_items[i].text, L),
                                    style: TextStyle(
                                      fontWeight: _items[i].enabled
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: _items[i].enabled
                                          ? AppColors.ink
                                          : AppColors.inkSoft,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        _items[i].format12h(context),
                                        style: const TextStyle(
                                          color: AppColors.muted,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _items[i].enabled
                                              ? const Color(0xFF141414)
                                              : AppColors.peachBg,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          _items[i].enabled
                                              ? L('alarm_on')
                                              : L('alarm_off'),
                                          style: TextStyle(
                                            color: _items[i].enabled
                                                ? AppColors.success
                                                : AppColors.muted,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              constraints: const BoxConstraints(),
                              padding: const EdgeInsets.all(6),
                              icon: const Icon(
                                Icons.notifications_active_outlined,
                                size: 20,
                              ),
                              color: AppColors.primary,
                              tooltip: L('notify_now'),
                              onPressed: () {
                                final display = _getLocalizedTaskText(
                                  _items[i].text,
                                  L,
                                );
                                _testAlarmNow(
                                  id: _items[i].id,
                                  customTitle: '⏰ $display',
                                  customBody: _buildSpokenMessage(
                                    _items[i].text,
                                    L,
                                  ),
                                );
                              },
                            ),
                            IconButton(
                              constraints: const BoxConstraints(),
                              padding: const EdgeInsets.all(6),
                              icon: const Icon(Icons.delete_outline, size: 20),
                              color: AppColors.muted,
                              tooltip: L('delete_reminder'),
                              onPressed: () => _delete(i),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Sleek Instagram / iOS style heads-up floating notification banner at top of screen.
class _InstagramTopBanner extends StatefulWidget {
  const _InstagramTopBanner({
    required this.title,
    required this.body,
    required this.timeLabel,
    required this.showStop,
    required this.onStop,
    required this.onDismiss,
  });

  final String title;
  final String body;
  final String timeLabel;
  final bool showStop;
  final VoidCallback onStop;
  final VoidCallback onDismiss;

  @override
  State<_InstagramTopBanner> createState() => _InstagramTopBannerState();
}

class _InstagramTopBannerState extends State<_InstagramTopBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, -1.2),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
    Future.delayed(Duration(seconds: widget.showStop ? 12 : 5), () {
      if (mounted) _dismiss();
    });
  }

  Future<void> _dismiss() async {
    if (!mounted) return;
    await _ctrl.reverse();
    if (mounted) widget.onDismiss();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    return Positioned(
      top: topPadding + 10,
      left: 12,
      right: 12,
      child: SlideTransition(
        position: _slide,
        child: Material(
          color: Colors.transparent,
          child: GestureDetector(
            onTap: _dismiss,
            onVerticalDragEnd: (_) => _dismiss(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xF518181B),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white24),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.primary, Color(0xFFE74C3C)],
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.alarm_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'MOMUCOO • ALARM',
                              style: TextStyle(
                                color: Color(0xFFF87171),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              widget.timeLabel,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.body,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                          ),
                        ),
                        if (widget.showStop) ...[
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: widget.onStop,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                LocalizationService.tr('stop_alarm'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: _dismiss,
                    child: const Icon(
                      Icons.close,
                      color: Colors.white54,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
