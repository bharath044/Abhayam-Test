import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

class AdminCredentialsPage extends StatefulWidget {
  final Profile profile;

  const AdminCredentialsPage({
    super.key,
    required this.profile,
  });

  @override
  State<AdminCredentialsPage> createState() => _AdminCredentialsPageState();
}

class _AdminCredentialsPageState extends State<AdminCredentialsPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _admins = [];
  String _searchQuery = '';
  final Set<String> _revealedPasswords = {};

  @override
  void initState() {
    super.initState();
    _loadAdmins();
  }

  Future<void> _loadAdmins() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Api.get('/admin/credentials', useCache: false);
      if (!mounted) return;
      if (res is List) {
        setState(() {
          _admins = List<Map<String, dynamic>>.from(res);
          _loading = false;
        });
      } else {
        setState(() {
          _admins = [];
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception:', '').trim();
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filteredAdmins {
    if (_searchQuery.trim().isEmpty) return _admins;
    final q = _searchQuery.toLowerCase().trim();
    return _admins.where((a) {
      final name = (a['full_name'] ?? '').toString().toLowerCase();
      final username = (a['username'] ?? '').toString().toLowerCase();
      final phone = (a['phone'] ?? '').toString().toLowerCase();
      final email = (a['email'] ?? '').toString().toLowerCase();
      return name.contains(q) || username.contains(q) || phone.contains(q) || email.contains(q);
    }).toList();
  }

  void _openCreateOrEditDialog([Map<String, dynamic>? existing]) {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?['full_name'] ?? '');
    final usernameCtrl = TextEditingController(text: existing?['username'] ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone'] ?? '');
    final emailCtrl = TextEditingController(text: existing?['email'] ?? '');
    final passwordCtrl = TextEditingController();
    final confirmPasswordCtrl = TextEditingController();

    bool obscurePass = true;
    bool obscureConfirm = true;
    bool saving = false;
    String? dialogError;
    final formKey = GlobalKey<FormState>();

    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          titlePadding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
          contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
          actionsPadding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
          title: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.navy.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.navy.withOpacity(0.15)),
                ),
                child: Icon(
                  isEdit ? Icons.edit_rounded : Icons.person_add_alt_1_rounded,
                  color: AppColors.navy,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEdit ? 'Edit Admin Credentials' : 'Create Admin Account',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.navy),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isEdit ? 'Update credentials for @${existing['username']}' : 'Create username and password for Admin access',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (dialogError != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded, color: Colors.red, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(dialogError!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
                            ),
                          ],
                        ),
                      ),

                    // Full Name
                    TextFormField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Admin Full Name *',
                        hintText: 'e.g. Bharath (Admin)',
                        prefixIcon: const Icon(Icons.person_rounded, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter admin full name' : null,
                    ),
                    const SizedBox(height: 14),

                    // Username
                    TextFormField(
                      controller: usernameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Login Username *',
                        hintText: 'e.g. admin, superadmin, bharath_admin',
                        prefixIcon: const Icon(Icons.alternate_email_rounded, size: 20),
                        helperText: 'Letters, numbers, underscores and dots (min 3 chars)',
                        helperStyle: const TextStyle(fontSize: 11),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (trimmed.isEmpty) return 'Please enter a username';
                        if (trimmed.length < 3) return 'Username must be at least 3 characters';
                        if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(trimmed)) {
                          return 'Only letters, numbers, underscores and dots allowed';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),

                    // Mobile Number
                    TextFormField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Mobile Number (Optional)',
                        hintText: 'e.g. 9876543210',
                        prefixIcon: const Icon(Icons.phone_android_rounded, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Email Address
                    TextFormField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: 'Email Address (Optional)',
                        hintText: 'e.g. admin@abhayam.in',
                        prefixIcon: const Icon(Icons.mail_outline_rounded, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Password
                    TextFormField(
                      controller: passwordCtrl,
                      obscureText: obscurePass,
                      decoration: InputDecoration(
                        labelText: isEdit ? 'New Password (leave blank to keep current)' : 'Login Password *',
                        hintText: 'Enter login password (min 4 characters)',
                        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                        suffixIcon: IconButton(
                          icon: Icon(obscurePass ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20),
                          onPressed: () => setDialogState(() => obscurePass = !obscurePass),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (!isEdit && trimmed.isEmpty) return 'Password is required for new admin';
                        if (trimmed.isNotEmpty && trimmed.length < 4) return 'Password must be at least 4 characters';
                        return null;
                      },
                    ),

                    if (!isEdit || passwordCtrl.text.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: confirmPasswordCtrl,
                        obscureText: obscureConfirm,
                        decoration: InputDecoration(
                          labelText: 'Confirm Password *',
                          hintText: 'Re-enter the password',
                          prefixIcon: const Icon(Icons.lock_clock_outlined, size: 20),
                          suffixIcon: IconButton(
                            icon: Icon(obscureConfirm ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20),
                            onPressed: () => setDialogState(() => obscureConfirm = !obscureConfirm),
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        validator: (v) {
                          if (passwordCtrl.text.trim().isNotEmpty && v != passwordCtrl.text) {
                            return 'Passwords do not match';
                          }
                          return null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: Colors.black54)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });

                      final body = {
                        if (isEdit) 'id': existing['id'],
                        'full_name': nameCtrl.text.trim(),
                        'username': usernameCtrl.text.trim(),
                        'phone': phoneCtrl.text.trim(),
                        'email': emailCtrl.text.trim(),
                        if (passwordCtrl.text.trim().isNotEmpty) 'password': passwordCtrl.text.trim(),
                      };

                      try {
                        if (isEdit) {
                          await Api.patch('/admin/credentials', body);
                        } else {
                          await Api.post('/admin/credentials', body);
                        }
                        if (context.mounted) {
                          Navigator.pop(ctx, true);
                        }
                      } catch (e) {
                        setDialogState(() {
                          dialogError = e.toString().replaceAll('Exception:', '').replaceAll('HTTP 400:', '').trim();
                          saving = false;
                        });
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Text(isEdit ? 'Save Changes' : 'Create Admin', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    ).then((saved) {
      if (saved == true) {
        _loadAdmins();
        AppPopup.showSuccess(
          context,
          title: isEdit ? 'Admin Updated' : 'Admin Created',
          message: isEdit
              ? 'Admin credentials for @${usernameCtrl.text.trim()} updated successfully.'
              : 'Admin account @${usernameCtrl.text.trim()} created! You can now log in using this username.',
        );
      }
    });
  }

  Future<void> _confirmDeleteAdmin(Map<String, dynamic> admin) async {
    final username = admin['username'] ?? admin['full_name'] ?? 'Admin';
    final adminId = admin['id'];

    if (_admins.length <= 1) {
      AppPopup.showError(
        context,
        title: 'Action Denied',
        message: 'Cannot delete the only remaining administrator account in the system.',
      );
      return;
    }

    if (adminId == widget.profile.id) {
      AppPopup.showError(
        context,
        title: 'Action Denied',
        message: 'You cannot delete your own active administrator account while logged in.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
            SizedBox(width: 10),
            Text('Delete Admin Account?', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.navy)),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete administrator account "@$username"?\n\nThis user will immediately lose access to the Admin portal.',
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.black54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Admin', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await Api.delete('/admin/credentials?id=$adminId');
        await _loadAdmins();
        if (mounted) {
          AppPopup.showSuccess(
            context,
            title: 'Admin Deleted',
            message: 'Administrator account "@$username" was deleted successfully.',
          );
        }
      } catch (e) {
        if (mounted) {
          AppPopup.showError(
            context,
            title: 'Delete Failed',
            message: e.toString().replaceAll('Exception:', '').trim(),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;

    return RefreshIndicator(
      onRefresh: _loadAdmins,
      child: ListView(
        padding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 24 : 14,
          vertical: 16,
        ),
        children: [
          // Navy Hero Header Card
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.navy, Color(0xFF1E293B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.navy.withOpacity(0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: EdgeInsets.all(isDesktop ? 22 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.gold.withOpacity(0.4)),
                      ),
                      child: const Icon(Icons.admin_panel_settings_rounded, color: AppColors.gold, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Admin User Credentials',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Create, edit and manage system administrator accounts. Set custom usernames and passwords to open and access the admin console.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _buildHeaderStatPill(
                                icon: Icons.security_rounded,
                                label: 'Total Admins',
                                value: '${_admins.length}',
                                color: const Color(0xFF38BDF8),
                              ),
                              _buildHeaderStatPill(
                                icon: Icons.check_circle_outline_rounded,
                                label: 'Status',
                                value: 'Active Access',
                                color: const Color(0xFF10B981),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (isDesktop) ...[
                      const SizedBox(width: 16),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: AppColors.navy,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 2,
                        ),
                        onPressed: () => _openCreateOrEditDialog(),
                        icon: const Icon(Icons.add_moderator_rounded, size: 20),
                        label: const Text('+ Create Admin User', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                      ),
                    ],
                  ],
                ),
                if (!isDesktop) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navy,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => _openCreateOrEditDialog(),
                      icon: const Icon(Icons.add_moderator_rounded, size: 20),
                      label: const Text('+ Create Admin User', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Search and Filters Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: const [
                BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 2)),
              ],
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, color: Colors.black45, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search administrator by name, username, mobile, or email...',
                      hintStyle: TextStyle(fontSize: 13.5, color: Colors.black45),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 18, color: Colors.black45),
                    onPressed: () => setState(() => _searchQuery = ''),
                  ),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh_rounded, color: AppColors.navy, size: 22),
                  onPressed: _loadAdmins,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Body: Loading / Error / Empty / List
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(child: CircularProgressIndicator(color: AppColors.navy)),
            )
          else if (_error != null)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.red, size: 36),
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 14)),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _loadAdmins,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          else if (_filteredAdmins.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 50, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(Icons.admin_panel_settings_outlined, size: 48, color: Colors.black38),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _searchQuery.isNotEmpty ? 'No administrators match "$_searchQuery"' : 'No Administrator accounts found',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Click "+ Create Admin User" to add a new administrator.',
                      style: TextStyle(fontSize: 13, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            for (final admin in _filteredAdmins)
              _buildAdminCard(context, admin, isDesktop),
          ],
        ],
      ),
    );
  }

  Widget _buildHeaderStatPill({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text('$label: ', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _buildAdminCard(BuildContext context, Map<String, dynamic> admin, bool isDesktop) {
    final id = admin['id'] ?? '';
    final name = admin['full_name'] ?? 'Admin';
    final username = admin['username'] ?? '';
    final phone = admin['phone'] ?? '';
    final email = admin['email'] ?? '';
    final role = (admin['role'] ?? 'admin').toString();
    final password = admin['password'] ?? '';
    final isSuperAdmin = role.toLowerCase().contains('super');
    final isMe = id == widget.profile.id;
    final isPasswordRevealed = _revealedPasswords.contains(id);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMe ? AppColors.navy.withOpacity(0.4) : const Color(0xFFE2E8F0),
          width: isMe ? 1.5 : 1,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      padding: EdgeInsets.all(isDesktop ? 18 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Avatar
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isSuperAdmin
                    ? [const Color(0xFFF59E0B), const Color(0xFFD97706)]
                    : [AppColors.navy, const Color(0xFF2563EB)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: (isSuperAdmin ? const Color(0xFFF59E0B) : AppColors.navy).withOpacity(0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : 'A',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20),
              ),
            ),
          ),

          const SizedBox(width: 14),

          // Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isSuperAdmin ? const Color(0xFFFEF3C7) : const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSuperAdmin ? const Color(0xFFFCD34D) : const Color(0xFFBFDBFE),
                        ),
                      ),
                      child: Text(
                        isSuperAdmin ? 'SUPER ADMIN' : 'ADMINISTRATOR',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isSuperAdmin ? const Color(0xFF92400E) : const Color(0xFF1D4ED8),
                        ),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('You', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 6),

                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    // Username pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.alternate_email_rounded, size: 13, color: AppColors.navy),
                          const SizedBox(width: 4),
                          Text(
                            username.isNotEmpty ? username : 'No username',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.navy),
                          ),
                        ],
                      ),
                    ),

                    // Phone
                    if (phone.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.phone_rounded, size: 13, color: Colors.black45),
                          const SizedBox(width: 4),
                          Text(phone, style: const TextStyle(fontSize: 12, color: Colors.black87)),
                        ],
                      ),

                    // Email
                    if (email.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.mail_outline_rounded, size: 13, color: Colors.black45),
                          const SizedBox(width: 4),
                          Text(email, style: const TextStyle(fontSize: 12, color: Colors.black87)),
                        ],
                      ),
                  ],
                ),

                const SizedBox(height: 6),

                // Password row with show/hide
                Row(
                  children: [
                    const Icon(Icons.lock_outline_rounded, size: 13, color: Colors.black45),
                    const SizedBox(width: 4),
                    const Text('Password: ', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
                    Text(
                      isPasswordRevealed
                          ? (password.isNotEmpty ? password : 'None')
                          : '••••••••',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isPasswordRevealed ? FontWeight.bold : FontWeight.normal,
                        color: isPasswordRevealed ? const Color(0xFFB45309) : Colors.black87,
                        letterSpacing: isPasswordRevealed ? 0 : 2,
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () {
                        setState(() {
                          if (isPasswordRevealed) {
                            _revealedPasswords.remove(id);
                          } else {
                            _revealedPasswords.add(id);
                          }
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Icon(
                          isPasswordRevealed ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                          size: 15,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Actions
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Edit Admin Credentials',
                icon: const Icon(Icons.edit_rounded, color: AppColors.navy, size: 20),
                onPressed: () => _openCreateOrEditDialog(admin),
              ),
              IconButton(
                tooltip: 'Delete Admin Account',
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 20),
                onPressed: () => _confirmDeleteAdmin(admin),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
