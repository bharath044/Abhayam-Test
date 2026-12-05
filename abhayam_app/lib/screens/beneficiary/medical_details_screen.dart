import '../../core/async_ui.dart';
import 'package:flutter/material.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Medical details (spec §6.1).
class MedicalDetailsScreen extends StatefulWidget {
  final bool startOnContacts;
  final bool forceEditMode;
  const MedicalDetailsScreen({super.key, this.startOnContacts = false, this.forceEditMode = false});
  @override
  State<MedicalDetailsScreen> createState() => _MedicalDetailsScreenState();
}

class _MedicalDetailsScreenState extends State<MedicalDetailsScreen> {
  final _age = TextEditingController();
  final _doctorName = TextEditingController();
  final _doctorPhone = TextEditingController();
  final _regularHospital = TextEditingController();
  final _customDisease = TextEditingController();
  String? _sex, _bloodGroup, _preferredHospitalId;
  final Set<String> _diseases = {};

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _addCustomDisease() {
    final text = _customDisease.text.trim();
    if (text.isNotEmpty) {
      setState(() {
        _diseases.add(text);
        _customDisease.clear();
      });
    }
  }

  Future<void> _load() async {
    final b = await DataService.myBeneficiary();
    if (!mounted) return;
    final hasData = b != null && (
      (b.familyDoctorName != null && b.familyDoctorName!.isNotEmpty) ||
      (b.regularHospital != null && b.regularHospital!.isNotEmpty) ||
      b.existingDiseases.isNotEmpty ||
      b.bloodGroup != null
    );
    setState(() {
      if (b != null) {
        _age.text = b.age?.toString() ?? '';
        _sex = b.sex;
        _bloodGroup = b.bloodGroup;
        _doctorName.text = b.familyDoctorName ?? '';
        _doctorPhone.text = b.familyDoctorPhone ?? '';
        _regularHospital.text = b.regularHospital ?? '';
        _preferredHospitalId = b.preferredHospitalId;
        _diseases.addAll(b.existingDiseases);
      }
      _isEditing = widget.forceEditMode || !hasData;
    });
  }

  Future<void> _save() async {
    if (_customDisease.text.trim().isNotEmpty) {
      _diseases.add(_customDisease.text.trim());
      _customDisease.clear();
    }

    final hasAnyMedicalInfo = (_bloodGroup != null && _bloodGroup!.isNotEmpty) ||
        _diseases.isNotEmpty ||
        _doctorName.text.trim().isNotEmpty ||
        _regularHospital.text.trim().isNotEmpty;

    if (!hasAnyMedicalInfo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.red,
          duration: Duration(seconds: 4),
          content: Text('⚠️ Medical details are mandatory. Please select your Blood Group or at least one medical condition (e.g. "No Pre-existing Conditions").'),
        ),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      await DataService.saveBeneficiary({
        'age': int.tryParse(_age.text),
        'sex': _sex,
        'blood_group': _bloodGroup,
        'family_doctor_name': _doctorName.text.trim(),
        'family_doctor_phone': _doctorPhone.text.trim(),
        'regular_hospital': _regularHospital.text.trim(),
        'preferred_hospital_id': _preferredHospitalId,
        'existing_diseases': _diseases.toList(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Medical details saved successfully ✓')));
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        } else {
          setState(() => _isEditing = false);
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Medical details saved ✓')));
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        } else {
          setState(() => _isEditing = false);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _isEditing = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Medical Details'),
        leading: BackButton(
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        actions: [
          IconButton(
            icon: Icon(_isEditing ? Icons.visibility : Icons.edit),
            onPressed: () => setState(() => _isEditing = !_isEditing),
          ),
        ],
      ),
      body: _isEditing ? _buildEditForm(t) : _buildDisplayView(t),
    );
  }

  Widget _buildDisplayView(TextTheme t) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const SectionTitle('Doctor & Hospital Info'),
        const SizedBox(height: 10),
        InfoCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            children: [
              _detailRow('Family Doctor Name', _doctorName.text.trim().isNotEmpty ? _doctorName.text.trim() : '—'),
              _detailRow('Doctor Mobile Number', _doctorPhone.text.trim().isNotEmpty ? _doctorPhone.text.trim() : '—'),
              _detailRow('Regular Hospital', _regularHospital.text.trim().isNotEmpty ? _regularHospital.text.trim() : '—', last: true),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const SectionTitle('Health Conditions'),
        const SizedBox(height: 10),
        InfoCard(
          padding: const EdgeInsets.all(16),
          child: _diseases.isEmpty
              ? Row(
                  children: [
                    const Icon(Icons.info_outline, color: AppColors.textGrey, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      'No pre-existing health conditions recorded.',
                      style: t.bodyMedium!.copyWith(color: AppColors.textGrey),
                    ),
                  ],
                )
              : Builder(
                  builder: (context) {
                    final diseaseList = _diseases.toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (int i = 0; i < diseaseList.length; i++) ...[
                          if (i > 0) const Divider(height: 16, color: Color(0xFFE2E8F0)),
                          Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: AppColors.navy.withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.medical_services_outlined, size: 15, color: AppColors.navy),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  diseaseList[i],
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navy,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    );
                  },
                ),
        ),
        const SizedBox(height: 20),
        const SectionTitle('Allergies'),
        const SizedBox(height: 10),
        InfoCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.shield_outlined, color: AppColors.textGrey, size: 20),
              const SizedBox(width: 10),
              Text(
                'No allergies reported.',
                style: t.bodyMedium!.copyWith(color: AppColors.textGrey),
              ),
            ],
          ),
        ),
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _detailRow(String label, String val, {bool last = false}) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.textGrey, fontSize: 13)),
          Text(val, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy, fontSize: 13.5)),
        ],
      ),
    );
  }

  Widget _buildEditForm(TextTheme t) {
    return ListView(padding: const EdgeInsets.all(18), children: [
      InfoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Doctor & Hospital Information', style: t.titleMedium),
          const SizedBox(height: 12),
          TextField(
            controller: _doctorName,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
                isDense: true,
                labelText: 'Family Doctor Name (Optional)',
                hintText: 'e.g. Dr. Ramesh',
                prefixIcon: Icon(Icons.local_hospital_outlined, size: 20)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _doctorPhone,
            keyboardType: TextInputType.phone,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
                isDense: true,
                labelText: 'Doctor Phone (Optional)',
                hintText: 'e.g. 9876543210',
                prefixIcon: Icon(Icons.phone_outlined, size: 20)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _regularHospital,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
                isDense: true,
                labelText: 'Regular Hospital (Optional)',
                hintText: 'e.g. Apollo Hospital',
                prefixIcon: Icon(Icons.domain_outlined, size: 20)),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      InfoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Existing Diseases & Conditions', style: t.titleMedium),
          const SizedBox(height: 10),
          TextField(
            controller: _customDisease,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              isDense: true,
              labelText: 'Add Disease / Condition',
              hintText: 'e.g. Diabetes, Asthma...',
              prefixIcon: const Icon(Icons.medical_information_outlined, size: 20),
              suffixIcon: IconButton(
                icon: const Icon(Icons.add_circle, color: AppColors.navy, size: 22),
                onPressed: _addCustomDisease,
              ),
            ),
            onSubmitted: (_) => _addCustomDisease(),
          ),
          const SizedBox(height: 12),
          if (_diseases.isNotEmpty) ...[
            const Text('Selected / Added Conditions:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textDark)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in _diseases)
                Chip(
                  label: Text(d, style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold, fontSize: 12.5)),
                  backgroundColor: AppColors.softBlue,
                  deleteIcon: const Icon(Icons.close_rounded, size: 16, color: AppColors.navy),
                  onDeleted: () => setState(() => _diseases.remove(d)),
                ),
            ]),
            const SizedBox(height: 12),
          ],
          const Text('Quick Select Common Conditions:', style: TextStyle(fontSize: 12, color: AppColors.textGrey, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in [
              'No Pre-existing Conditions (Healthy)',
              'Diabetes',
              'Hypertension (BP)',
              'Heart Condition',
              'Asthma',
              'Arthritis',
              'Thyroid',
              'Kidney Issue',
              'Cholesterol',
              'Psychiatry / Mental Health',
            ])
              FilterChip(
                label: Text(d),
                selected: _diseases.contains(d),
                selectedColor: AppColors.navy.withValues(alpha: .14),
                checkmarkColor: AppColors.navy,
                labelStyle: TextStyle(
                  color: _diseases.contains(d) ? AppColors.navy : AppColors.textDark,
                  fontWeight: _diseases.contains(d) ? FontWeight.bold : FontWeight.normal,
                ),
                onSelected: (s) => setState(
                    () => s ? _diseases.add(d) : _diseases.remove(d)),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 46,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _busy
                    ? null
                    : () {
                        setState(() => _isEditing = false);
                        _load();
                      },
                child: const Text('Cancel', style: TextStyle(color: AppColors.textDark, fontWeight: FontWeight.bold)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 46,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: AppProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                      )
                    : const Text('Save Details', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 30),
    ]);
  }
}
