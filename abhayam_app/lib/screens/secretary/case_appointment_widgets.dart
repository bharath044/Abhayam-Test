import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models.dart';

class CaseAppointmentLabel extends StatelessWidget {
  final SosCase sosCase;
  final DateTime? overrideDate;
  final VoidCallback? onTap;
  const CaseAppointmentLabel({super.key, required this.sosCase, this.overrideDate, this.onTap});

  @override
  Widget build(BuildContext context) {
    final date = overrideDate ?? sosCase.appointmentAt;
    if (date == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF93C5FD), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.event_available_rounded, size: 13.5, color: Color(0xFF1D4ED8)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  'Appt: ${DateFormat('dd MMM yyyy · hh:mm a').format(date)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E40AF),
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(Icons.edit_rounded, size: 11, color: Color(0xFF2563EB)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class AppointmentTodayFilter extends StatelessWidget {
  final bool selected;
  final ValueChanged<bool> onChanged;
  final DateTime? customDate;
  final ValueChanged<DateTime?> onCustomDateChanged;

  const AppointmentTodayFilter({
    super.key,
    required this.selected,
    required this.onChanged,
    this.customDate,
    required this.onCustomDateChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hasCustom = customDate != null;
    final isAll = !selected && !hasCustom;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            ChoiceChip(
              label: const Text('All requests'),
              selected: isAll,
              onSelected: (_) {
                onCustomDateChanged(null);
                onChanged(false);
              },
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text("Today's appointments"),
              selected: selected && !hasCustom,
              onSelected: (_) {
                onCustomDateChanged(null);
                onChanged(true);
              },
            ),
            const SizedBox(width: 8),
            FilterChip(
            avatar: Icon(
              Icons.calendar_month_rounded,
              size: 15,
              color: hasCustom ? Colors.white : const Color(0xFF2563EB),
            ),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hasCustom
                      ? 'Appt: ${DateFormat('dd MMM yyyy').format(customDate!)}'
                      : 'Pick Date 📅',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: hasCustom ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                if (hasCustom) ...[
                  const SizedBox(width: 5),
                  InkWell(
                    onTap: () {
                      onCustomDateChanged(null);
                      onChanged(false);
                    },
                    child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                  ),
                ],
              ],
            ),
            selected: hasCustom,
            selectedColor: const Color(0xFF2563EB),
            showCheckmark: false,
            onSelected: (_) async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: customDate ?? now,
                firstDate: DateTime(now.year - 2, 1, 1),
                lastDate: DateTime(now.year + 3, 12, 31),
                helpText: 'Select Appointment Date',
              );
              if (picked != null) {
                onChanged(false);
                onCustomDateChanged(picked);
              }
            },
          ),
        ],
      ),
    ),
    );
  }
}

class CaseAppointmentPicker extends StatelessWidget {
  final DateTime? value;
  final bool enabled;
  final ValueChanged<DateTime?> onChanged;
  const CaseAppointmentPicker({
    super.key,
    this.value,
    this.enabled = true,
    required this.onChanged,
  });

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final firstDay = DateUtils.dateOnly(now);
    final initial = value != null && value!.isAfter(now) ? value! : now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDay,
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: 'Appointment date',
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'Appointment time',
    );
    if (time == null || !context.mounted) return;
    final appointment = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!appointment.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose a future appointment date and time.'),
        ),
      );
      return;
    }
    onChanged(appointment);
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Appointment date & time',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Optional for immediate assistance. Saved when you assign staff.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: enabled ? () => _pick(context) : null,
            icon: const Icon(Icons.event),
            label: Text(
              value == null
                  ? 'Choose date & time'
                  : DateFormat('dd MMM yyyy · hh:mm a').format(value!),
            ),
          ),
          if (value != null)
            TextButton(
              onPressed: enabled ? () => onChanged(null) : null,
              child: const Text('Clear appointment'),
            ),
        ],
      ),
    ),
  );
}
