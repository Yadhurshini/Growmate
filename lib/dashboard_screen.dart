import 'package:flutter/material.dart';
import '../models/reminder.dart';
import 'add_reminder_screen.dart';
import 'edit_reminder_screen.dart';
import 'calendar_screen.dart';
import 'notification_settings_screen.dart';
import '../widgets/reminder_card.dart';
import '../widgets/stats_card.dart';
import 'services/api_service.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  CropType? selectedCrop;
  List<Reminder> reminders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReminders();
  }

  // ── Load reminders from backend ─────────────────────────────────────────────
  Future<void> _loadReminders() async {
    setState(() => _loading = true);
    final data = await ApiService.getReminders();
    setState(() {
      reminders = data.map((r) => Reminder(
        id:            r['id'].toString(),
        fieldName:     r['field_name']     ?? '',
        cropType:      r['crop_type'] == 'Corn' ? CropType.corn : CropType.paddy,
        reminderType:  _parseReminderType(r['reminder_type']),
        dateTime:      DateTime.parse(r['date_time']),
        notes:         r['notes'],
        isCompleted:   (r['is_completed'] ?? 0) == 1,
      )).toList();
      _loading = false;
    });
  }

  ReminderType _parseReminderType(String? t) {
    switch (t) {
      case 'sowing':      return ReminderType.sowing;
      case 'fertilizing': return ReminderType.fertilizing;
      case 'harvesting':  return ReminderType.harvesting;
      default:            return ReminderType.irrigation;
    }
  }

  // ── Delete reminder ─────────────────────────────────────────────────────────
  Future<void> _deleteReminder(Reminder r) async {
    final ok = await ApiService.deleteReminder(int.parse(r.id));
    if (ok) {
      setState(() => reminders.removeWhere((x) => x.id == r.id));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reminder deleted'), backgroundColor: Colors.red));
    }
  }

  // ── Toggle complete ─────────────────────────────────────────────────────────
  Future<void> _toggleComplete(Reminder r) async {
    final newVal = !r.isCompleted;
    final ok = await ApiService.updateReminder(int.parse(r.id), {
      'title':         r.reminderTypeString,
      'reminder_type': r.reminderType.name,
      'crop_type':     r.cropTypeString,
      'field_name':    r.fieldName,
      'date_time':     r.dateTime.toIso8601String(),
      'is_completed':  newVal ? 1 : 0,
    });
    if (ok) {
      setState(() {
        final idx = reminders.indexWhere((x) => x.id == r.id);
        if (idx != -1) reminders[idx] = r.copyWith(isCompleted: newVal);
      });
    }
  }

  List<Reminder> get _filtered => selectedCrop == null
      ? reminders
      : reminders.where((r) => r.cropType == selectedCrop).toList();

  int get _pendingCount  => reminders.where((r) => !r.isCompleted).length;
  int get _overdueCount  => reminders.where((r) =>
      !r.isCompleted && r.dateTime.isBefore(DateTime.now())).length;
  int get _completedCount => reminders.where((r) => r.isCompleted).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F0),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: const Color(0xFF2E7D32),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Farm Reminders',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20)),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const NotificationSettingsScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => CalendarScreen(reminders: reminders))),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadReminders,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(context,
              MaterialPageRoute(builder: (_) => const AddReminderScreen()));
          _loadReminders(); // refresh after adding
        },
        backgroundColor: const Color(0xFF2E7D32),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add Reminder',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF2E7D32)))
          : RefreshIndicator(
              onRefresh: _loadReminders,
              color: const Color(0xFF2E7D32),
              child: CustomScrollView(
                slivers: [
                  // ── Stats strip ───────────────────────────────────────────
                  SliverToBoxAdapter(
                    child: Container(
                      color: const Color(0xFF2E7D32),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Row(
                        children: [
                          Expanded(child: StatsCard(
                            label: 'Pending', value: '$_pendingCount',
                            color: Colors.orange, icon: Icons.pending_actions, count: _pendingCount,)),
                          const SizedBox(width: 8),
                          Expanded(child: StatsCard(
                            label: 'Overdue', value: '$_overdueCount',
                            color: Colors.red, icon: Icons.warning_amber_rounded, count: _overdueCount,)),
                          const SizedBox(width: 8),
                          Expanded(child: StatsCard(
                            label: 'Done', value: '$_completedCount',
                            color: Colors.green, icon: Icons.check_circle_outline, count: _completedCount,)),
                        ],
                      ),
                    ),
                  ),

                  // ── Crop filter chips ─────────────────────────────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(children: [
                        _filterChip('All',   null),
                        const SizedBox(width: 8),
                        _filterChip('🌾 Paddy', CropType.paddy),
                        const SizedBox(width: 8),
                        _filterChip('🌽 Corn',  CropType.corn),
                      ]),
                    ),
                  ),

                  // ── Reminder list ─────────────────────────────────────────
                  _filtered.isEmpty
                      ? SliverFillRemaining(
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.notifications_none_rounded,
                                    size: 64, color: Colors.grey[300]),
                                const SizedBox(height: 16),
                                Text('No reminders yet',
                                    style: TextStyle(color: Colors.grey[500],
                                        fontSize: 16, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 8),
                                Text('Tap + to add your first reminder',
                                    style: TextStyle(color: Colors.grey[400], fontSize: 13)),
                              ],
                            ),
                          ),
                        )
                      : SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (ctx, i) {
                                final r = _filtered[i];
                                return Dismissible(
                                  key: Key(r.id),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 20),
                                    margin: const EdgeInsets.only(bottom: 12),
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: const Icon(Icons.delete_rounded,
                                        color: Colors.white, size: 28),
                                  ),
                                  onDismissed: (_) => _deleteReminder(r),
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: GestureDetector(
                                      onLongPress: () => _toggleComplete(r),
                                      child: ReminderCard(
                                        reminder: r,
                                        onTap: () async {
                                          await Navigator.push(ctx,
                                            MaterialPageRoute(
                                              builder: (_) => EditReminderScreen(
                                                initialReminder: r,
                                                onSave: (updated) async {
                                                  await ApiService.updateReminder(
                                                    int.parse(updated.id), {
                                                      'title':         updated.reminderTypeString,
                                                      'reminder_type': updated.reminderType.name,
                                                      'crop_type':     updated.cropTypeString,
                                                      'field_name':    updated.fieldName,
                                                      'date_time':     updated.dateTime.toIso8601String(),
                                                      'is_completed':  updated.isCompleted ? 1 : 0,
                                                    },
                                                  );
                                                  _loadReminders();
                                                },
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                );
                              },
                              childCount: _filtered.length,
                            ),
                          ),
                        ),
                ],
              ),
            ),
    );
  }

  Widget _filterChip(String label, CropType? crop) {
    final selected = selectedCrop == crop;
    return GestureDetector(
      onTap: () => setState(() => selectedCrop = crop),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2E7D32) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? const Color(0xFF2E7D32) : Colors.grey.shade300),
        ),
        child: Text(label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.grey[700],
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            fontSize: 13,
          )),
      ),
    );
  }
}
