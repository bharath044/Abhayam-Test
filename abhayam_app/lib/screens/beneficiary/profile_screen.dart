import '../../core/logout_progress.dart';
import '../../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/image_picker_helper.dart';
import 'medical_details_screen.dart';
import '../login_screen.dart';

/// My Profile — matches the deck: navy header with initials avatar + member
/// card, Personal Details table, Nominee card, privacy note.
class ProfileScreen extends StatefulWidget {
  final Profile profile;
  final VoidCallback? onBackToHome;
  final bool forceEditMode;
  final bool forceNomineeEdit;
  const ProfileScreen({
    super.key,
    required this.profile,
    this.onBackToHome,
    this.forceEditMode = false,
    this.forceNomineeEdit = false,
  });
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Profile _profile = widget.profile;
  Beneficiary? _ben;
  List<Map<String, dynamic>> _contacts = [];
  bool _loaded = false;
  bool _loading = false;
  bool _loadFailed = false;
  bool _openedInitialEditor = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    if (mounted) setState(() => _loadFailed = false);
    try {
      // Fetch independent sections together; publish one complete screen.
      final results = await Future.wait<Object?>([
        DataService.myBeneficiary(requireSuccessfulFetch: true),
        AuthService.myProfile(),
        DataService.getEmergencyContacts(_profile.id, true),
      ]);
      if (!mounted) return;
      setState(() {
        final p = results[1] as Profile?;
        if (p != null) _profile = p;
        _ben = results[0] as Beneficiary?;
        _contacts = results[2] as List<Map<String, dynamic>>;
        _loaded = true;
      });
      if (!_openedInitialEditor) {
        _openedInitialEditor = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (widget.forceNomineeEdit) {
            _editNomineeModal();
          } else if (widget.forceEditMode) {
            _editPersonalDetails();
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      _loading = false;
    }
  }

  Future<void> _changePhotoModal() async {
    String selectedUrl = _profile.photoUrl ?? '';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Select / Upload Profile Photo 📷',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.navy)),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Center(
                child: InitialsAvatar(
                  name: _profile.fullName,
                  photoUrl: selectedUrl,
                  radius: 44,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.camera_alt_rounded, size: 20),
                      label: const Text('Live Camera', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      onPressed: () {
                        pickImagePlatform(
                          liveCamera: true,
                          onSelected: (result) async {
                            setModalState(() => selectedUrl = result);
                            await DataService.saveProfile({'photo_url': result, 'avatar_url': result});
                            try {
                              await supa.from('profiles').update({'photo_url': result, 'avatar_url': result}).eq('id', AuthService.currentUserId);
                            } catch (_) {}
                            if (mounted) {
                              Navigator.pop(sheetContext);
                              await _load();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Profile photo updated via Live Camera! 🎉')),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navy,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.upload_file_rounded, size: 20),
                      label: const Text('Upload File', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      onPressed: () {
                        pickImagePlatform(
                          liveCamera: false,
                          onSelected: (result) async {
                            setModalState(() => selectedUrl = result);
                            await DataService.saveProfile({'photo_url': result, 'avatar_url': result});
                            try {
                              await supa.from('profiles').update({'photo_url': result, 'avatar_url': result}).eq('id', AuthService.currentUserId);
                            } catch (_) {}
                            if (mounted) {
                              Navigator.pop(sheetContext);
                              await _load();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Profile photo uploaded successfully! 🎉')),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
              if (selectedUrl.isNotEmpty) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.delete_outline, color: AppColors.red, size: 18),
                    label: const Text('Remove Profile Photo', style: TextStyle(color: AppColors.red, fontWeight: FontWeight.bold)),
                    onPressed: () async {
                      await DataService.saveProfile({'photo_url': '', 'avatar_url': ''});
                      try {
                        await supa.from('profiles').update({'photo_url': '', 'avatar_url': ''}).eq('id', AuthService.currentUserId);
                      } catch (_) {}
                      if (mounted) {
                        Navigator.pop(sheetContext);
                        await _load();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Profile photo removed')),
                        );
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editPersonalDetails() async {
    final freshBen = await DataService.myBeneficiary() ?? _ben;
    final freshProfile = await AuthService.myProfile() ?? _profile;
    final freshContacts = await DataService.getEmergencyContacts(freshProfile.id);

    final p = freshProfile;
    final b = freshBen;
    final contacts = freshContacts.isNotEmpty ? freshContacts : _contacts;

    final nameCtrl = TextEditingController(text: p.fullName);
    final phoneCtrl = TextEditingController(text: p.phone ?? '');
    final emailCtrl = TextEditingController(text: p.email ?? '');
    final ageCtrl = TextEditingController(text: b?.age != null ? b!.age.toString() : '');
    final addressCtrl = TextEditingController(text: p.address ?? '');

    final firstContact = contacts.isNotEmpty ? contacts.first : <String, dynamic>{};
    final secondContact = contacts.length > 1 ? contacts[1] : <String, dynamic>{};

    final nominee1NameCtrl = TextEditingController(text: firstContact['name']?.toString() ?? '');
    final nominee1PhoneCtrl = TextEditingController(text: firstContact['phone']?.toString() ?? '');
    final nominee1RelCtrl = TextEditingController(text: firstContact['relationship']?.toString() ?? '');
    final nominee1PwdCtrl = TextEditingController(text: '123456');

    final nominee2NameCtrl = TextEditingController(text: secondContact['name']?.toString() ?? '');
    final nominee2PhoneCtrl = TextEditingController(text: secondContact['phone']?.toString() ?? '');
    final nominee2RelCtrl = TextEditingController(text: secondContact['relationship']?.toString() ?? '');
    final nominee2PwdCtrl = TextEditingController(text: '123456');

    // Attempt to load current passwords if set
    final cNom1 = (firstContact['phone']?.toString() ?? '').replaceAll(RegExp(r'\D'), '');
    if (cNom1.isNotEmpty) {
      supa.from('profiles').select('password').eq('phone', cNom1).maybeSingle().then((res) {
        if (res != null && res['password'] != null && res['password'].toString().isNotEmpty) {
          nominee1PwdCtrl.text = res['password'].toString();
        }
      }).catchError((_) {});
    }
    final cNom2 = (secondContact['phone']?.toString() ?? '').replaceAll(RegExp(r'\D'), '');
    if (cNom2.isNotEmpty) {
      supa.from('profiles').select('password').eq('phone', cNom2).maybeSingle().then((res) {
        if (res != null && res['password'] != null && res['password'].toString().isNotEmpty) {
          nominee2PwdCtrl.text = res['password'].toString();
        }
      }).catchError((_) {});
    }

    final newPwdCtrl = TextEditingController();
    final confirmPwdCtrl = TextEditingController();
    bool showPwdSection = false;
    bool hideNewPwd = true;
    bool hideConfirmPwd = true;

    String? bloodGroup = b?.bloodGroup;
    String sex = b?.sex ?? 'Male';

    final bloodGroups = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];
    final sexOptions = ['Male', 'Female', 'Other'];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Edit Personal & 2 Nominee Details',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.navy)),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(sheetContext),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Full Name (Verified)',
                    prefixIcon: Icon(Icons.person_outline),
                    helperText: 'Name cannot be changed for security & identity verification',
                    helperStyle: TextStyle(fontSize: 11, color: AppColors.textGrey),
                    filled: true,
                    fillColor: Color(0xFFF1F5F9),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  onChanged: (_) => setSheetState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Mobile Number',
                    counterText: '',
                    prefixIcon: const Icon(Icons.phone_outlined),
                    errorText: (phoneCtrl.text.isNotEmpty && phoneCtrl.text.length < 10)
                        ? '⚠️ Mobile number must be 10 digits (${phoneCtrl.text.length}/10)'
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  enableSuggestions: false,
                  spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                  decoration: const InputDecoration(
                    labelText: 'Email Address / மின்னஞ்சல்',
                    hintText: 'e.g. name@example.com',
                    prefixIcon: Icon(Icons.email_outlined),
                    helperText: 'Teleconsultation and update emails will be sent here',
                    helperStyle: TextStyle(fontSize: 11, color: AppColors.textGrey),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Age (yrs)', prefixIcon: Icon(Icons.cake_outlined)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: sexOptions.contains(sex) ? sex : 'Male',
                        decoration: const InputDecoration(labelText: 'Gender', prefixIcon: Icon(Icons.wc_outlined)),
                        items: sexOptions.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                        onChanged: (val) {
                          if (val != null) setSheetState(() => sex = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: bloodGroups.contains(bloodGroup) ? bloodGroup : null,
                  hint: const Text('Select Blood Group'),
                  decoration: const InputDecoration(labelText: 'Blood Group', prefixIcon: Icon(Icons.bloodtype_outlined)),
                  items: bloodGroups.map((bg) => DropdownMenuItem(value: bg, child: Text(bg))).toList(),
                  onChanged: (val) {
                    if (val != null) setSheetState(() => bloodGroup = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: addressCtrl,
                  maxLines: 2,
                  autocorrect: false,
                  enableSuggestions: false,
                  spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                  decoration: const InputDecoration(labelText: 'Address', prefixIcon: Icon(Icons.location_on_outlined)),
                ),
                const SizedBox(height: 16),
                // Password Change Section
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.lock_outline, color: AppColors.navy, size: 18),
                              SizedBox(width: 8),
                              Text('Change Password', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppColors.navy)),
                            ],
                          ),
                          TextButton(
                            onPressed: () => setSheetState(() => showPwdSection = !showPwdSection),
                            child: Text(showPwdSection ? 'Hide' : 'Update Password', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      if (showPwdSection) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: newPwdCtrl,
                          obscureText: hideNewPwd,
                          decoration: InputDecoration(
                            labelText: 'New Password (min 6 chars)',
                            prefixIcon: const Icon(Icons.lock_reset_rounded),
                            suffixIcon: IconButton(
                              icon: Icon(hideNewPwd ? Icons.visibility_off : Icons.visibility),
                              onPressed: () => setSheetState(() => hideNewPwd = !hideNewPwd),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: confirmPwdCtrl,
                          obscureText: hideConfirmPwd,
                          decoration: InputDecoration(
                            labelText: 'Confirm New Password',
                            prefixIcon: const Icon(Icons.lock_reset_rounded),
                            suffixIcon: IconButton(
                              icon: Icon(hideConfirmPwd ? Icons.visibility_off : Icons.visibility),
                              onPressed: () => setSheetState(() => hideConfirmPwd = !hideConfirmPwd),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                // --- NOMINEE 1 ---
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.navy.withValues(alpha: .15)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.family_restroom, color: AppColors.navy, size: 20),
                          SizedBox(width: 8),
                          Text('Nominee 1 (Main Emergency Contact)',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.navy)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee1NameCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Nominee 1 Full Name *',
                            hintText: 'e.g. Girija',
                            prefixIcon: Icon(Icons.person_pin_outlined)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee1PhoneCtrl,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Nominee 1 Mobile (Login Username) *',
                          hintText: 'e.g. 9876543210',
                          counterText: '',
                          prefixIcon: const Icon(Icons.phone_outlined),
                          errorText: (nominee1PhoneCtrl.text.isNotEmpty && nominee1PhoneCtrl.text.length < 10)
                              ? '⚠️ Nominee 1 mobile must be 10 digits (${nominee1PhoneCtrl.text.length}/10)'
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee1PwdCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nominee 1 Password',
                          hintText: 'Enter password (Default: 123456)',
                          prefixIcon: Icon(Icons.lock_outline),
                          helperText: 'Nominee 1 will use this password to log in',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee1RelCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Relationship (e.g. Son, Daughter, Spouse)',
                            hintText: 'e.g. Son',
                            prefixIcon: Icon(Icons.people_outline)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // --- NOMINEE 2 ---
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.gold.withValues(alpha: .3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.person_add_alt_1, color: AppColors.navy, size: 20),
                          SizedBox(width: 8),
                          Text('Nominee 2 (Backup Emergency Contact)',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.navy)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee2NameCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Nominee 2 Full Name',
                            hintText: 'e.g. Karthik',
                            prefixIcon: Icon(Icons.person_pin_outlined)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee2PhoneCtrl,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Nominee 2 Mobile (Login Username)',
                          hintText: 'e.g. 9000000008',
                          counterText: '',
                          prefixIcon: const Icon(Icons.phone_outlined),
                          errorText: (nominee2PhoneCtrl.text.isNotEmpty && nominee2PhoneCtrl.text.length < 10)
                              ? '⚠️ Nominee 2 mobile must be 10 digits (${nominee2PhoneCtrl.text.length}/10)'
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee2PwdCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nominee 2 Password',
                          hintText: 'Enter password (Default: 123456)',
                          prefixIcon: Icon(Icons.lock_outline),
                          helperText: 'Nominee 2 will use this password to log in',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee2RelCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Relationship (e.g. Daughter, Brother)',
                            hintText: 'e.g. Daughter',
                            prefixIcon: Icon(Icons.people_outline)),
                      ),
                    ],
                  ),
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
                          onPressed: () => Navigator.pop(sheetContext),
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
                          onPressed: () async {
                            try {
                              final name = nameCtrl.text.trim();
                              final phone = phoneCtrl.text.trim();
                              final email = emailCtrl.text.trim();
                              final address = addressCtrl.text.trim();
                              final age = int.tryParse(ageCtrl.text.trim());

                              if (showPwdSection && newPwdCtrl.text.isNotEmpty) {
                                if (newPwdCtrl.text.length < 6) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('New password must be at least 6 characters')),
                                  );
                                  return;
                                }
                                if (newPwdCtrl.text != confirmPwdCtrl.text) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('New password and confirm password do not match')),
                                  );
                                  return;
                                }
                                await AuthService.changePassword(newPwdCtrl.text.trim());
                              }

                              await DataService.saveProfile({
                                'phone': phone,
                                'email': email,
                                'address': address,
                              });
                              await DataService.saveBeneficiary({
                                if (bloodGroup != null && bloodGroup!.isNotEmpty) 'blood_group': bloodGroup,
                                'sex': sex,
                                if (age != null) 'age': age,
                              });

                              final nom1Name = nominee1NameCtrl.text.trim();
                              final nom1Phone = nominee1PhoneCtrl.text.trim();
                              final nom1Pwd = nominee1PwdCtrl.text.trim().isNotEmpty ? nominee1PwdCtrl.text.trim() : '123456';
                              final nom1Rel = nominee1RelCtrl.text.trim().isNotEmpty ? nominee1RelCtrl.text.trim() : 'Nominee 1';

                              final nom2Name = nominee2NameCtrl.text.trim();
                              final nom2Phone = nominee2PhoneCtrl.text.trim();
                              final nom2Pwd = nominee2PwdCtrl.text.trim().isNotEmpty ? nominee2PwdCtrl.text.trim() : '123456';
                              final nom2Rel = nominee2RelCtrl.text.trim().isNotEmpty ? nominee2RelCtrl.text.trim() : 'Nominee 2';

                              final cleanBenPhone = phone.replaceAll(RegExp(r'\D'), '');
                              final cleanNom1Phone = nom1Phone.replaceAll(RegExp(r'\D'), '');
                              final cleanNom2Phone = nom2Phone.replaceAll(RegExp(r'\D'), '');

                              if (cleanNom1Phone.isNotEmpty && cleanNom1Phone == cleanBenPhone) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: AppColors.red,
                                    content: Text('⚠️ Nominee 1 mobile cannot be the same as the Beneficiary mobile number.'),
                                  ),
                                );
                                return;
                              }
                              if (cleanNom2Phone.isNotEmpty && cleanNom2Phone == cleanBenPhone) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: AppColors.red,
                                    content: Text('⚠️ Nominee 2 mobile cannot be the same as the Beneficiary mobile number.'),
                                  ),
                                );
                                return;
                              }
                              if (cleanNom1Phone.isNotEmpty && cleanNom2Phone.isNotEmpty && cleanNom1Phone == cleanNom2Phone) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: AppColors.red,
                                    content: Text('⚠️ Nominee 1 and Nominee 2 must have distinct mobile numbers to prevent login password conflicts.'),
                                  ),
                                );
                                return;
                              }

                              if (nom1Name.isNotEmpty) {
                                await DataService.saveEmergencyContact(1, {
                                  'name': nom1Name,
                                  'phone': nom1Phone,
                                  'relationship': nom1Rel,
                                });

                                if (nom1Phone.isNotEmpty) {
                                  AuthService.registerLocalNominee(nom1Phone, nom1Pwd, '$nom1Name ($nom1Rel)');
                                  try {
                                    await supa.from('profiles').update({'password': nom1Pwd}).eq('phone', cleanNom1Phone);
                                  } catch (_) {}
                                  try {
                                    await AuthService.registerAsAdmin(
                                      phone: nom1Phone,
                                      password: nom1Pwd,
                                      fullName: '$nom1Name ($nom1Rel)',
                                      role: 'nominee',
                                    );
                                  } catch (_) {}
                                }
                              }

                              if (nom2Name.isNotEmpty) {
                                await DataService.saveEmergencyContact(2, {
                                  'name': nom2Name,
                                  'phone': nom2Phone,
                                  'relationship': nom2Rel,
                                });

                                if (nom2Phone.isNotEmpty) {
                                  AuthService.registerLocalNominee(nom2Phone, nom2Pwd, '$nom2Name ($nom2Rel)');
                                  try {
                                    await supa.from('profiles').update({'password': nom2Pwd}).eq('phone', cleanNom2Phone);
                                  } catch (_) {}
                                  try {
                                    await AuthService.registerAsAdmin(
                                      phone: nom2Phone,
                                      password: nom2Pwd,
                                      fullName: '$nom2Name ($nom2Rel)',
                                      role: 'nominee',
                                    );
                                  } catch (_) {}
                                }
                              }

                              if (mounted) {
                                Navigator.pop(sheetContext);
                                await _load();
                                if (widget.forceNomineeEdit || widget.forceEditMode) {
                                  if (Navigator.canPop(context)) {
                                    Navigator.pop(context);
                                  }
                                }
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('✅ Profile details updated successfully! 🎉'),
                                    backgroundColor: AppColors.green,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Could not update details: $e')),
                                );
                              }
                            }
                          },
                          child: const Text('Save Changes', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editNomineeModal() async {
    final firstContact = _contacts.isNotEmpty ? _contacts.first : <String, dynamic>{};
    final secondContact = _contacts.length > 1 ? _contacts[1] : <String, dynamic>{};

    final nominee1NameCtrl = TextEditingController(text: firstContact['name']?.toString() ?? '');
    final nominee1PhoneCtrl = TextEditingController(text: firstContact['phone']?.toString() ?? '');
    final nominee1RelCtrl = TextEditingController(text: firstContact['relationship']?.toString() ?? 'Son');
    final nominee1PwdCtrl = TextEditingController(text: '123456');

    final nominee2NameCtrl = TextEditingController(text: secondContact['name']?.toString() ?? '');
    final nominee2PhoneCtrl = TextEditingController(text: secondContact['phone']?.toString() ?? '');
    final nominee2RelCtrl = TextEditingController(text: secondContact['relationship']?.toString() ?? 'Daughter');
    final nominee2PwdCtrl = TextEditingController(text: '123456');

    // Attempt to load current passwords if set
    final cNom1 = (firstContact['phone']?.toString() ?? '').replaceAll(RegExp(r'\D'), '');
    if (cNom1.isNotEmpty) {
      supa.from('profiles').select('password').eq('phone', cNom1).maybeSingle().then((res) {
        if (res != null && res['password'] != null && res['password'].toString().isNotEmpty) {
          nominee1PwdCtrl.text = res['password'].toString();
        }
      }).catchError((_) {});
    }
    final cNom2 = (secondContact['phone']?.toString() ?? '').replaceAll(RegExp(r'\D'), '');
    if (cNom2.isNotEmpty) {
      supa.from('profiles').select('password').eq('phone', cNom2).maybeSingle().then((res) {
        if (res != null && res['password'] != null && res['password'].toString().isNotEmpty) {
          nominee2PwdCtrl.text = res['password'].toString();
        }
      }).catchError((_) {});
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Edit Emergency Nominees (2 Nominees)',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: AppColors.navy)),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(sheetContext),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // --- NOMINEE 1 ---
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: .06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.navy.withValues(alpha: .15)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.family_restroom, color: AppColors.navy, size: 20),
                          SizedBox(width: 8),
                          Text('Nominee 1 (Main Emergency Contact)',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.navy)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee1NameCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Nominee 1 Full Name *',
                            hintText: 'e.g. Girija',
                            prefixIcon: Icon(Icons.person_pin_outlined)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee1PhoneCtrl,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Nominee 1 Mobile (Login Username) *',
                          hintText: 'e.g. 9876543210',
                          counterText: '',
                          prefixIcon: const Icon(Icons.phone_outlined),
                          errorText: (nominee1PhoneCtrl.text.isNotEmpty && nominee1PhoneCtrl.text.length < 10)
                              ? '⚠️ Nominee 1 mobile must be 10 digits (${nominee1PhoneCtrl.text.length}/10)'
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee1PwdCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nominee 1 Password',
                          hintText: 'Enter password (Default: 123456)',
                          prefixIcon: Icon(Icons.lock_outline),
                          helperText: 'Nominee 1 will use this password to log in',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee1RelCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Relationship (e.g. Son, Daughter, Spouse)',
                            hintText: 'e.g. Son',
                            prefixIcon: Icon(Icons.people_outline)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // --- NOMINEE 2 ---
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.gold.withValues(alpha: .3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.person_add_alt_1, color: AppColors.navy, size: 20),
                          SizedBox(width: 8),
                          Text('Nominee 2 (Backup Emergency Contact)',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.navy)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee2NameCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Nominee 2 Full Name',
                            hintText: 'e.g. Karthik',
                            prefixIcon: Icon(Icons.person_pin_outlined)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee2PhoneCtrl,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Nominee 2 Mobile (Login Username)',
                          hintText: 'e.g. 9000000008',
                          counterText: '',
                          prefixIcon: const Icon(Icons.phone_outlined),
                          errorText: (nominee2PhoneCtrl.text.isNotEmpty && nominee2PhoneCtrl.text.length < 10)
                              ? '⚠️ Nominee 2 mobile must be 10 digits (${nominee2PhoneCtrl.text.length}/10)'
                              : null,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee2PwdCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nominee 2 Password',
                          hintText: 'Enter password (Default: 123456)',
                          prefixIcon: Icon(Icons.lock_outline),
                          helperText: 'Nominee 2 will use this password to log in',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: nominee2RelCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Relationship (e.g. Daughter, Brother)',
                            hintText: 'e.g. Daughter',
                            prefixIcon: Icon(Icons.people_outline)),
                      ),
                    ],
                  ),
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
                          onPressed: () => Navigator.pop(sheetContext),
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
                          onPressed: () async {
                            try {
                              final nom1Name = nominee1NameCtrl.text.trim();
                              final nom1Phone = nominee1PhoneCtrl.text.trim();
                              final nom1Pwd = nominee1PwdCtrl.text.trim().isNotEmpty ? nominee1PwdCtrl.text.trim() : '123456';
                              final nom1Rel = nominee1RelCtrl.text.trim().isNotEmpty ? nominee1RelCtrl.text.trim() : 'Nominee 1';

                              final nom2Name = nominee2NameCtrl.text.trim();
                              final nom2Phone = nominee2PhoneCtrl.text.trim();
                              final nom2Pwd = nominee2PwdCtrl.text.trim().isNotEmpty ? nominee2PwdCtrl.text.trim() : '123456';
                              final nom2Rel = nominee2RelCtrl.text.trim().isNotEmpty ? nominee2RelCtrl.text.trim() : 'Nominee 2';

                              final cleanBenPhone = (widget.profile?.phone ?? AuthService.demoSessionProfile?.phone ?? '').replaceAll(RegExp(r'\D'), '');
                              final cleanNom1Phone = nom1Phone.replaceAll(RegExp(r'\D'), '');
                              final cleanNom2Phone = nom2Phone.replaceAll(RegExp(r'\D'), '');

                              if (cleanNom1Phone.isNotEmpty && cleanNom1Phone == cleanBenPhone) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: AppColors.red,
                                    content: Text('⚠️ Nominee 1 mobile cannot be the same as the Beneficiary mobile number.'),
                                  ),
                                );
                                return;
                              }
                              if (cleanNom2Phone.isNotEmpty && cleanNom2Phone == cleanBenPhone) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: AppColors.red,
                                    content: Text('⚠️ Nominee 2 mobile cannot be the same as the Beneficiary mobile number.'),
                                  ),
                                );
                                return;
                              }
                              if (cleanNom1Phone.isNotEmpty && cleanNom2Phone.isNotEmpty && cleanNom1Phone == cleanNom2Phone) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: AppColors.red,
                                    content: Text('⚠️ Nominee 1 and Nominee 2 must have distinct mobile numbers to prevent login password conflicts.'),
                                  ),
                                );
                                return;
                              }

                              if (nom1Name.isNotEmpty) {
                                await DataService.saveEmergencyContact(1, {
                                  'name': nom1Name,
                                  'phone': nom1Phone,
                                  'relationship': nom1Rel,
                                });

                                if (nom1Phone.isNotEmpty) {
                                  AuthService.registerLocalNominee(nom1Phone, nom1Pwd, '$nom1Name ($nom1Rel)');
                                  try {
                                    await supa.from('profiles').update({'password': nom1Pwd}).eq('phone', cleanNom1Phone);
                                  } catch (_) {}
                                  try {
                                    await AuthService.registerAsAdmin(
                                      phone: nom1Phone,
                                      password: nom1Pwd,
                                      fullName: '$nom1Name ($nom1Rel)',
                                      role: 'nominee',
                                    );
                                  } catch (_) {}
                                }
                              }

                              if (nom2Name.isNotEmpty) {
                                await DataService.saveEmergencyContact(2, {
                                  'name': nom2Name,
                                  'phone': nom2Phone,
                                  'relationship': nom2Rel,
                                });

                                if (nom2Phone.isNotEmpty) {
                                  AuthService.registerLocalNominee(nom2Phone, nom2Pwd, '$nom2Name ($nom2Rel)');
                                  try {
                                    await supa.from('profiles').update({'password': nom2Pwd}).eq('phone', cleanNom2Phone);
                                  } catch (_) {}
                                  try {
                                    await AuthService.registerAsAdmin(
                                      phone: nom2Phone,
                                      password: nom2Pwd,
                                      fullName: '$nom2Name ($nom2Rel)',
                                      role: 'nominee',
                                    );
                                  } catch (_) {}
                                }
                              }

                              if (mounted) {
                                Navigator.pop(sheetContext);
                                await _load();
                                if (widget.forceNomineeEdit || widget.forceEditMode) {
                                  if (Navigator.canPop(context)) {
                                    Navigator.pop(context);
                                  }
                                }
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Nominee accounts & details saved successfully! 🎉')),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Could not save nominee: $e')),
                                );
                              }
                            }
                          },
                          child: const Text('Save Nominees', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEditMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            const Text('Edit Profile Information',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.navy)),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.person_outline, color: AppColors.navy),
              title: const Text('Edit Personal Details'),
              subtitle: const Text('Name, phone, age, blood group, address'),
              onTap: () {
                Navigator.pop(ctx);
                _editPersonalDetails();
              },
            ),
            ListTile(
              leading: const Icon(Icons.medical_information_outlined, color: AppColors.red),
              title: const Text('Edit Medical Details'),
              subtitle: const Text('Conditions, doctor & regular hospital info'),
              onTap: () async {
                Navigator.pop(ctx);
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const MedicalDetailsScreen()));
                _load();
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;

    if (!_loaded) {
      return Scaffold(
        backgroundColor: AppColors.cream,
        appBar: AppBar(title: const Text('My Profile'),
          leading: BackButton(onPressed: widget.onBackToHome)),
        body: Center(child: _loadFailed
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Unable to load your profile.'),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ])
          : const Column(mainAxisSize: MainAxisSize.min, children: [
              AppProgressIndicator(), SizedBox(height: 16),
              Text('Loading your profile…'),
            ])),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, children: [
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 46),
            child: SafeArea(
              bottom: false,
              child: Column(children: [
                Row(children: [
                  BackButton(color: Colors.white, onPressed: () {
                    if (widget.onBackToHome != null) {
                      widget.onBackToHome!();
                    } else if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    }
                  }),
                  const Expanded(
                    child: Text('My Profile',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w700)),
                  ),
                  TextButton(
                    onPressed: _showEditMenu,
                    child: const Text('Edit',
                        style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
                  ),
                ]),
              ]),
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -34),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(children: [
                // Member card
                InfoCard(
                  child: Column(children: [
                    Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        InitialsAvatar(
                          name: p.fullName,
                          photoUrl: p.photoUrl,
                          radius: 42,
                        ),
                        InkWell(
                          onTap: _changePhotoModal,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.navy,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.camera_alt, size: 14, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _changePhotoModal,
                      icon: const Icon(Icons.photo_camera_outlined, size: 14, color: AppColors.navy),
                      label: Text(
                        (p.photoUrl != null && p.photoUrl!.isNotEmpty) ? 'Change Photo' : 'Add Photo',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.navy),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(p.fullName,
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy)),
                    if (_ben?.code != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('Member ID: ${_ben!.code}',
                            style: const TextStyle(
                                color: AppColors.textGrey, fontSize: 13)),
                      ),
                  ]),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(child: SectionTitle('Personal Details')),
                    InkWell(
                      onTap: _editPersonalDetails,
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit_outlined, size: 15, color: AppColors.navy),
                            SizedBox(width: 4),
                            Text('Edit', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700, fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                InfoCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(children: [
                    _detail('Mobile Number', (p.phone != null && p.phone!.isNotEmpty) ? p.phone! : '—'),
                    _detail('Email Address', (p.email != null && p.email!.isNotEmpty) ? p.email! : '—'),
                    _detail('Age & Gender', _ben?.age != null ? '${_ben!.age} yrs (${_ben?.sex ?? "—"})' : (_ben?.sex != null ? _ben!.sex! : '—')),
                    _detail('Blood Group', (_ben?.bloodGroup != null && _ben!.bloodGroup!.isNotEmpty) ? _ben!.bloodGroup! : '—'),
                    _detail('Health Conditions', (_ben?.existingDiseases != null && _ben!.existingDiseases.isNotEmpty) ? _ben!.existingDiseases.join(', ') : '—'),
                    _detail('Address', (p.address != null && p.address!.isNotEmpty) ? p.address! : '—', last: true),
                  ]),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(child: SectionTitle('Nominee')),
                    InkWell(
                      onTap: _editNomineeModal,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.navy,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_contacts.isEmpty ? Icons.person_add_alt_1_rounded : Icons.edit_outlined, size: 16, color: Colors.white),
                            const SizedBox(width: 6),
                            Text(_contacts.isEmpty ? '+ Add Nominee' : 'Edit Nominee',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_contacts.isEmpty)
                  InkWell(
                    onTap: _editNomineeModal,
                    borderRadius: BorderRadius.circular(14),
                    child: InfoCard(
                      child: Row(children: [
                        const Icon(Icons.info_outline, color: AppColors.navy),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                              'No nominee added yet. Tap here or "+ Add Nominee" button to add family who should be alerted.',
                              style: TextStyle(
                                  fontSize: 13, color: AppColors.navy, fontWeight: FontWeight.w600)),
                        ),
                        const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.navy),
                      ]),
                    ),
                  )
                else
                  for (final c in _contacts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InfoCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          InitialsAvatar(name: c['name'] ?? '?'),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(c['name'] ?? '—',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textDark)),
                                  Text(
                                      [c['relationship'], c['phone']]
                                          .whereType<String>()
                                          .join(' · '),
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppColors.textGrey)),
                                ]),
                          ),
                          if (c['phone'] != null && c['phone'].toString().isNotEmpty)
                            InkWell(
                              onTap: () => launchUrl(Uri.parse('tel:${c['phone']}')),
                              borderRadius: BorderRadius.circular(20),
                              child: const CircleAvatar(
                                radius: 18,
                                backgroundColor: Color(0xFFE8F5E9),
                                child: Icon(Icons.call, color: AppColors.green, size: 18),
                              ),
                            ),
                        ]),
                      ),
                    ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: AppColors.green.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(14)),
                  child: const Row(children: [
                    Icon(Icons.verified_user_outlined, color: AppColors.green, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                          'Your profile & care preferences are securely saved and up to date.',
                          style: TextStyle(
                              fontSize: 12.5, color: AppColors.textDark, fontWeight: FontWeight.w500)),
                    ),
                  ]),
                ),
                const SizedBox(height: 24),
                InkWell(
                  onTap: () async {
                    if (!await logoutWithProgress(context)) return;
                    if (context.mounted) {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                        (r) => false,
                      );
                    }
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: double.infinity,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.red),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.logout, color: AppColors.red, size: 18),
                        SizedBox(width: 8),
                        Text('Logout', style: TextStyle(color: AppColors.red, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 100),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _detail(String label, String value, {bool last = false}) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: AppColors.textGrey, fontSize: 13.5)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(value,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark)),
                ),
              ],
            ),
          ),
          if (!last) const Divider(height: 1),
        ],
      );

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'A';
    return parts.length == 1
        ? parts.first.substring(0, 1).toUpperCase()
        : (parts.first[0] + parts.last[0]).toUpperCase();
  }
}
