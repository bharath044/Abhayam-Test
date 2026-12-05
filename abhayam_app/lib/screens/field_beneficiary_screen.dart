import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'create_request_dialog.dart';

/// Field Beneficiary Screen:
/// - If [manage] is true (Admin / Coordinator):
///   * Displays all field-registered beneficiaries in an elegant, responsive card view.
///   * Top search bar filtering by Name, Age, Beneficiary ID (BEN-...), or Phone.
///   * 1-click '+ Raise Request' to immediately open CreateRequestDialog with beneficiary pre-filled.
///   * 'Edit Mobile' to add/update mobile number on the same record without duplicating.
/// - If [manage] is false (Field Executive):
///   * Beneficiary creation form with 'Mobile Number Not Available' checkbox and auto-generated sequential ID.
class FieldBeneficiaryScreen extends StatefulWidget {
  final bool manage;
  final Profile? profile;
  const FieldBeneficiaryScreen({super.key, this.manage = false, this.profile});

  @override
  State<FieldBeneficiaryScreen> createState() => _FieldBeneficiaryScreenState();
}

class _FieldBeneficiaryScreenState extends State<FieldBeneficiaryScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _password = TextEditingController();
  final _searchCtrl = TextEditingController();

  String _searchQuery = '';
  String _filter = 'all'; // 'all', 'no_mobile', 'with_mobile'

  bool _unavailable = false;
  bool _busy = false;
  String? _error;
  String? _createdCode;
  List<dynamic> _records = [];
  Map<String, dynamic>? _selected;

  @override
  void initState() {
    super.initState();
    if (widget.manage) _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final rows = await Api.get('/field-beneficiaries', useCache: false);
      if (mounted) setState(() => _records = List<dynamic>.from(rows));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _createdCode = null;
    });
    try {
      final data = {
        'full_name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'address': _address.text.trim(),
        'password': _password.text,
        'mobile_unavailable': _unavailable,
      };
      if (widget.manage) {
        await Api.patch('/field-beneficiaries/${_selected!['id']}', data);
        if (!mounted) return;
        setState(() => _selected = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Mobile updated on the same beneficiary record. Password verification is required at login.',
            ),
            backgroundColor: Color(0xFF16A34A),
          ),
        );
        await _load();
      } else {
        final result = await Api.post('/field-beneficiaries', data);
        if (!mounted) return;
        setState(() {
          _createdCode = result['beneficiary_code'].toString();
          _name.clear();
          _phone.clear();
          _address.clear();
          _password.clear();
          _unavailable = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _raiseRequestForBeneficiary(Map<String, dynamic> row) async {
    final prof = widget.profile ?? await AuthService.myProfile() ?? AuthService.demoSessionProfile ?? Profile(id: 'admin', role: 'admin', fullName: 'Administrator');
    if (!mounted) return;
    final res = await CreateRequestDialog.show(
      context,
      currentProfile: prof,
      isFieldExec: false,
      initialBeneficiary: row,
      onRequestCreated: () {
        SosService.refreshLiveQueueNow();
        _load();
      },
    );
    if (res != null && mounted) {
      SosService.refreshLiveQueueNow();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Care request created for ${row['full_name'] ?? 'Beneficiary'}! 🎉'),
          backgroundColor: const Color(0xFF16A34A),
        ),
      );
    }
  }

  bool _matchesFilter(Map<String, dynamic> row) {
    final phone = (row['phone'] ?? '').toString().trim();
    final hasPhone = phone.isNotEmpty && phone != 'null' && phone != 'None';

    // Strictly show ONLY beneficiaries without mobile number on this page
    if (hasPhone) return false;

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      final name = (row['full_name'] ?? '').toString().toLowerCase();
      final code = (row['beneficiary_code'] ?? '').toString().toLowerCase();
      final id = (row['id'] ?? '').toString().toLowerCase();
      final addr = (row['address'] ?? '').toString().toLowerCase();
      final age = (row['age'] ?? '').toString().toLowerCase();
      final bloodGroup = (row['blood_group'] ?? '').toString().toLowerCase();
      final sex = (row['sex'] ?? '').toString().toLowerCase();

      final cleanDigits = q.replaceAll(RegExp(r'\D'), '');

      final matches = name.contains(q) ||
          code.contains(q) ||
          id.contains(q) ||
          (cleanDigits.isNotEmpty && code.contains(cleanDigits)) ||
          (cleanDigits.isNotEmpty && age == cleanDigits) ||
          addr.contains(q) ||
          bloodGroup.contains(q) ||
          sex.contains(q);

      if (!matches) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _password.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;
    final isMobile = width < 650;

    final withoutMobileRecords = _records.where((r) {
      final p = (r['phone'] ?? '').toString().trim();
      return p.isEmpty || p == 'null' || p == 'None';
    }).toList();
    final filtered = withoutMobileRecords.where((r) => _matchesFilter(Map<String, dynamic>.from(r))).toList();
    final totalCount = withoutMobileRecords.length;

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: widget.manage
          ? null
          : AppBar(
              backgroundColor: AppColors.navy,
              foregroundColor: Colors.white,
              elevation: 1,
              title: const Text(
                'Create Beneficiary',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
              ),
            ),
      body: widget.manage && _selected != null
          ? _buildEditMobileView()
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.navy,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  isMobile ? 12 : 24,
                  isMobile ? 12 : 20,
                  isMobile ? 12 : 24,
                  40,
                ),
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(_error!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                  if (_createdCode != null)
                    Container(
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF86EFAC)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SelectableText(
                              'Beneficiary created successfully!\nUnique Beneficiary ID: $_createdCode',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (widget.manage) ...[
                    // ── 1. Top Header Hero Card ──
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(isMobile ? 14 : 20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.navy, Color(0xFF1E293B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.navy.withValues(alpha: 0.15),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    if (Navigator.canPop(context)) ...[
                                      IconButton(
                                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                                        tooltip: 'Back',
                                        onPressed: () => Navigator.pop(context),
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppColors.gold.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                                      ),
                                      child: const Icon(Icons.contact_phone_rounded, color: AppColors.gold, size: 24),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text(
                                            'Beneficiaries (Without Mobile Number)',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Beneficiaries registered without mobile numbers — Add mobile or raise service requests ($totalCount total)',
                                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                                tooltip: 'Refresh list',
                                onPressed: _busy ? null : _load,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _buildStatPill('Pending Mobile Number', '$totalCount', Icons.mobile_off_rounded, const Color(0xFFFBBF24), const Color(0xFFF59E0B).withValues(alpha: 0.15)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── 2. Prominent Search Box at Top ──
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade200),
                        boxShadow: const [
                          BoxShadow(color: Color(0x06000000), blurRadius: 8, offset: Offset(0, 2)),
                        ],
                      ),
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: InputDecoration(
                          hintText: isMobile
                              ? 'Search Name, Age, Beneficiary ID (BEN-...)...'
                              : 'Search by Name, Age, Beneficiary ID (BEN-...), or Area...',
                          hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.navy, size: 20),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.cancel_rounded, color: Colors.grey, size: 18),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                          focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.navy, width: 1.5)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── 3. Beneficiaries Grid / List ──
                    if (!_busy && filtered.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.search_off_rounded, size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 10),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? 'No beneficiaries match "$_searchQuery"'
                                    : 'No beneficiaries without mobile number found',
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                                textAlign: TextAlign.center,
                              ),
                              if (_searchQuery.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                TextButton.icon(
                                  icon: const Icon(Icons.clear_rounded, size: 16),
                                  label: const Text('Clear Search Filter'),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    else if (isDesktop)
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          mainAxisExtent: 185,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) => _buildBeneficiaryCard(Map<String, dynamic>.from(filtered[i])),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (ctx, i) => _buildBeneficiaryCard(Map<String, dynamic>.from(filtered[i])),
                      ),
                  ] else ...[
                    // Field Executive creation form
                    _buildCreationForm(),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildBeneficiaryCard(Map<String, dynamic> row) {
    final name = (row['full_name'] ?? 'Beneficiary').toString().trim();
    final code = (row['beneficiary_code'] ?? '').toString().trim();
    final phone = (row['phone'] ?? '').toString().trim();
    final hasPhone = phone.isNotEmpty && phone != 'null' && phone != 'None';
    final address = (row['address'] ?? '').toString().trim();
    final age = row['age']?.toString();
    final sex = row['sex']?.toString();
    final bloodGroup = row['blood_group']?.toString();
    final createdByName = (row['created_by_name'] ?? '').toString().trim();
    final createdByPhone = (row['created_by_phone'] ?? '').toString().trim();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Avatar + Name + Status + Code Pill
          Row(
            children: [
              InitialsAvatar(
                name: name,
                radius: 18,
                bg: AppColors.navy.withValues(alpha: 0.1),
                fg: AppColors.navy,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.navy,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: (hasPhone ? AppColors.green : const Color(0xFFF59E0B)).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            hasPhone ? 'Active' : 'Field Reg',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: hasPhone ? AppColors.green : const Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    if (code.isNotEmpty)
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: code));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Copied ID "$code" to clipboard'), duration: const Duration(seconds: 2)),
                          );
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.qr_code_2_rounded, size: 12, color: AppColors.navy),
                            const SizedBox(width: 4),
                            Text(
                              code,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.navy,
                                fontFamily: 'monospace',
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(Icons.copy_rounded, size: 11, color: AppColors.textGrey),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Row 2: Contact Info / Demographics
          Row(
            children: [
              if (hasPhone) ...[
                const Icon(Icons.phone_rounded, size: 13, color: AppColors.green),
                const SizedBox(width: 4),
                Text(
                  phone,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                ),
              ] else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.mobile_off_rounded, size: 12, color: Color(0xFFB45309)),
                      SizedBox(width: 4),
                      Text(
                        'No Mobile Number',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 8),
              if (age != null && age.isNotEmpty && age != 'null')
                Text('• $age yrs', style: const TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w600)),
              if (bloodGroup != null && bloodGroup.isNotEmpty && bloodGroup != 'null')
                Text(' • $bloodGroup', style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 5),

          // Row 3: Subtitle (Registered by / Address)
          Text(
            createdByName.isNotEmpty
                ? 'Reg by: $createdByName${createdByPhone.isNotEmpty ? " ($createdByPhone)" : ""}'
                : (address.isNotEmpty ? address : ''),
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),

          // Row 4: Action Buttons (Guaranteed visible, compact height 36)
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.add_task_rounded, size: 15),
                  label: const Text('+ Raise Request', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 1,
                  ),
                  onPressed: () => _raiseRequestForBeneficiary(row),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_rounded, size: 14, color: AppColors.navy),
                label: const Text('Edit Mobile', style: TextStyle(fontSize: 12.5, color: AppColors.navy, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppColors.navy.withValues(alpha: 0.35), width: 1.1),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => setState(() {
                  _selected = Map<String, dynamic>.from(row);
                  _phone.text = row['phone'] ?? '';
                  _password.clear();
                  _error = null;
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEditMobileView() {
    final name = _selected!['full_name'] ?? 'Beneficiary';
    final code = _selected!['beneficiary_code'] ?? '';

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: const [
              BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 3)),
            ],
          ),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Update Mobile Number',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$name — $code',
                          style: const TextStyle(fontSize: 13, color: AppColors.textGrey, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.arrow_back_rounded, size: 16),
                      label: const Text('Back to List'),
                      onPressed: _busy ? null : () => setState(() => _selected = null),
                    ),
                  ],
                ),
                const Divider(height: 28),
                TextFormField(
                  controller: _phone,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: '10-Digit Mobile Number',
                    hintText: 'e.g. 9876543210',
                    prefixIcon: Icon(Icons.phone_android_rounded, color: AppColors.navy),
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    return RegExp(r'^(?:\+91[ -]?)?[6-9][0-9]{9}$').hasMatch(value)
                        ? null
                        : 'Enter a valid 10-digit mobile number';
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _password,
                  enabled: !_busy,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Login Password (minimum 8 characters)',
                    prefixIcon: Icon(Icons.lock_outline_rounded, color: AppColors.navy),
                  ),
                  validator: (v) => (v ?? '').length < 8 ? 'Enter at least 8 characters' : null,
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: Color(0xFF1D4ED8), size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Adding a mobile number links it to the same Beneficiary record. The beneficiary will be able to log in with this number and password.',
                          style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('Save Mobile on Existing Record', style: TextStyle(fontWeight: FontWeight.bold)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCreationForm() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Beneficiary name'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter beneficiary name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Address'),
              maxLines: 2,
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mobile Number Not Available'),
              value: _unavailable,
              onChanged: _busy ? null : (v) => setState(() => _unavailable = v ?? false),
            ),
            TextFormField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: _unavailable ? 'Mobile number (optional)' : 'Mobile number',
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final value = (v ?? '').trim();
                if (_unavailable && value.isEmpty) return null;
                return RegExp(r'^(?:\+91[ -]?)?[6-9][0-9]{9}$').hasMatch(value)
                    ? null
                    : 'Enter a valid 10-digit mobile number';
              },
            ),
            if (!_unavailable || _phone.text.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Login password (minimum 8 characters)',
                ),
                validator: (v) => (v ?? '').length < 8 ? 'Enter at least 8 characters' : null,
              ),
            ],
            const SizedBox(height: 16),
            Text(
              _unavailable && _phone.text.trim().isEmpty
                  ? 'A sequential Beneficiary ID (e.g. BEN-2026-0001) will be generated. Login stays disabled until an Admin or Coordinator adds a valid mobile number and sets a password.'
                  : 'The beneficiary must verify their password at login.',
              style: const TextStyle(fontSize: 12, color: AppColors.textGrey),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('Create Beneficiary'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatPill(String label, String value, IconData icon, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Text('$label: ', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11)),
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label, IconData icon) {
    final isSelected = _filter == key;
    return ChoiceChip(
      selected: isSelected,
      onSelected: (_) => setState(() => _filter = key),
      avatar: Icon(icon, size: 14, color: isSelected ? Colors.white : AppColors.navy),
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        color: isSelected ? Colors.white : AppColors.navy,
      ),
      selectedColor: AppColors.navy,
      backgroundColor: const Color(0xFFF1F5F9),
      side: BorderSide(color: isSelected ? AppColors.navy : Colors.grey.shade300),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    );
  }

  Widget _buildMiniBadge(IconData icon, String text, {Color? color}) {
    final c = color ?? const Color(0xFF475569);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: c),
          const SizedBox(width: 3.5),
          Text(
            text,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c),
          ),
        ],
      ),
    );
  }
}
