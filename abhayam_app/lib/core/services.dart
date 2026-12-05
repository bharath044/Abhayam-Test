import 'dart:async';

import 'dart:math';

import 'package:flutter/material.dart';

import 'package:intl/intl.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:geolocator/geolocator.dart';

import 'dart:convert';

import 'sound_service_stub.dart'

    if (dart.library.html) 'sound_service_web.dart';

import 'models.dart';

import 'theme.dart';

import 'api_client.dart';

import 'case_edit_store.dart';

import '../screens/login_screen.dart';



import 'push_service.dart';



// `supa`, `User`, `Session`, `Api` now come from api_client.dart (Node/MySQL backend).

export 'api_client.dart' show supa, User, Session, AuthResponse, Api;



/// ─────────────────────── AUTH ───────────────────────

class AuthService {

  static User? get user => supa.auth.currentUser;

  static Profile? get demoSessionProfile => _demoSessionProfile;

  static String get currentUserId {

    if (supa.auth.currentUser != null) {

      return supa.auth.currentUser!.id;

    }

    if (_demoSessionProfile != null) {

      return _demoSessionProfile!.id;

    }

    return AuthService.currentProfileSync?.id ?? 'ben_user';

  }



  // ── Single Device Session Tracking ──

  static String? _currentSessionId;

  static Timer? _sessionMonitorTimer;

  static GlobalKey<NavigatorState>? _navKey;

  static bool _isLoggingOut = false;



  static String get currentSessionId => _currentSessionId ?? '';



  static void initSessionMonitor(GlobalKey<NavigatorState> navKey) {

    _navKey = navKey;

  }



  static void startSessionMonitor() {

    _sessionMonitorTimer?.cancel();

    _isLoggingOut = false;

  }



  static Future<void> recordNewSession(String userId, String phone) async {

    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');

    final newSessionId = 'sess_${DateTime.now().millisecondsSinceEpoch}_$cleanPhone';

    _currentSessionId = newSessionId;

    _isLoggingOut = false;



    try {

      final prefs = await SharedPreferences.getInstance();

      await prefs.setString('current_device_session_id', newSessionId);

    } catch (_) {}



    try {

      await supa.from('profiles').update({

        'last_session_id': newSessionId,

      }).eq('id', userId);

    } catch (_) {}



    if (cleanPhone.isNotEmpty) {

      try {

        await supa.from('profiles').update({

          'last_session_id': newSessionId,

        }).eq('phone', cleanPhone);

      } catch (_) {}

    }



    startSessionMonitor();

    if (PushService.instance.supported) {

      unawaited(PushService.instance.register(requestPermission: true));

    }

  }



  static Future<void> _handleConcurrentLogout() async {

    _sessionMonitorTimer?.cancel();

    _currentSessionId = null;

    _demoSessionProfile = null;

    _cachedMyProfile = null;

    try {

      final prefs = await SharedPreferences.getInstance();

      await prefs.remove('current_device_session_id');

      await prefs.remove('api_token');

      await prefs.remove('api_profile');

    } catch (_) {}

    await supa.auth.signOut();



    final nav = _navKey?.currentState;

    if (nav != null) {

      nav.pushAndRemoveUntil(

        MaterialPageRoute(builder: (_) => const LoginScreen()),

        (route) => false,

      );



      final ctx = _navKey?.currentContext;

      if (ctx != null) {

        showDialog(

          context: ctx,

          barrierDismissible: false,

          builder: (dialogCtx) => AlertDialog(

            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),

            title: Row(

              children: const [

                Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 28),

                SizedBox(width: 10),

                Text('Logged Out', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.navy)),

              ],

            ),

            content: const Text(

              'Your account was logged in on another device. For security, this session has been automatically logged out.\n\nஉங்கள் கணக்கு மற்றொரு சாதனத்தில் லாகின் செய்யப்பட்டதால், இந்த சாதனத்தில் தானாகவே லாக்அவுட் செய்யப்பட்டது.',

              style: TextStyle(fontSize: 13.5, height: 1.4, color: AppColors.navy),

            ),

            actions: [

              ElevatedButton(

                style: ElevatedButton.styleFrom(

                  backgroundColor: AppColors.navy,

                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),

                ),

                onPressed: () => Navigator.pop(dialogCtx),

                child: const Text('OK / சரி', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),

              ),

            ],

          ),

        );

      }

    }

  }



  static Future<void> signOut() async {

    _sessionMonitorTimer?.cancel();

    _currentSessionId = null;

    _demoSessionProfile = null;

    _cachedMyProfile = null;

    DataService.clearLocalCache();

    DataService._cachedEmergencyContacts.clear();

    try {

      final prefs = await SharedPreferences.getInstance();

      await prefs.remove('current_device_session_id');

      await prefs.remove('saved_beneficiary_json');

      await prefs.remove('saved_profile_photo_url');

      await prefs.remove('saved_profile_photo_current');

      await prefs.remove('api_profile');

      await prefs.remove('api_token');

      await prefs.remove('last_active_timestamp');

    } catch (_) {}

    // A new sign-in must not race the old logout and lose its new push session.

    await supa.auth.signOut();

  }





  static void updateDemoPhotoUrl(String photoUrl) {

    if (_demoSessionProfile != null) {

      _demoSessionProfile = Profile(

        id: _demoSessionProfile!.id,

        phone: _demoSessionProfile!.phone,

        fullName: _demoSessionProfile!.fullName,

        role: _demoSessionProfile!.role,

        email: _demoSessionProfile!.email,

        address: _demoSessionProfile!.address,

        volunteerType: _demoSessionProfile!.volunteerType,

        photoUrl: photoUrl,

      );

    }

  }



  /// Phone is stored as email alias for password login: <phone>@abhayam.app

  static String phoneEmail(String phone) =>

      '${phone.replaceAll(RegExp(r'\D'), '')}@abhayam.app';



  /// Registers a user via the backend WITHOUT overwriting the current admin session.

  /// Use this when an admin creates a new account from the admin panel.

  /// Returns the new user's profile map (with 'id', 'phone', 'role', etc).

  static Future<Map<String, dynamic>> registerAsAdmin({

    required String phone,

    required String password,

    required String fullName,

    String role = 'beneficiary',

    String? volunteerType,

    String? photoUrl,

    String? address,

    String? email,

    String? dob,

    String? doj,

    String? govtIdType,

    String? govtIdNumber,

    String? emgContact,

  }) async {

    final isDualRole = role == 'field_executive_volunteer' || role == 'both' || volunteerType == 'both';

    final isFieldExec = isDualRole || role == 'field_executive' || role == 'field_exec' || volunteerType == 'salaried';

    // For backend auth — use 'volunteer' (auth role), but profiles table keeps the real role

    final authRole = (isDualRole || isFieldExec || role == 'volunteer') ? 'volunteer' : role;

    final profileRole = isDualRole ? 'field_executive_volunteer' : (isFieldExec ? 'field_executive' : role); // real role for profiles

    final vType = isDualRole ? 'both' : (isFieldExec ? 'salaried' : (role == 'volunteer' ? (volunteerType ?? 'part_time') : null));

    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');



    // Try API endpoint first

    try {

      final body = {

        'phone': cleanPhone,

        'password': password,

        'full_name': fullName,

        'role': profileRole,

        'created_by': 'admin',

        'send_credentials': true,

        if (vType != null) 'volunteer_type': vType,

        if (photoUrl != null && photoUrl.isNotEmpty) 'photo_url': photoUrl,

        if (address != null && address.isNotEmpty) 'address': address,

        if (email != null && email.isNotEmpty) 'email': email,

      };

      final r = await Api.post('/auth/register', body);

      final prof = Map<String, dynamic>.from((r is Map ? r['profile'] : null) ?? r ?? {});

      if (prof['id'] != null && prof['id'].toString().isNotEmpty) {

        if (profileRole == 'beneficiary') {

          WhatsAppService.sendWelcome(phone: cleanPhone, fullName: fullName);

        }

        registerLocalAccount(cleanPhone, password, fullName, profileRole, volunteerType: vType);

        return prof;

      }

    } catch (_) {}



    // Fallback: direct API signup + profiles upsert

    // IMPORTANT: Save current session so admin/coordinator is not logged out

    supa.auth.saveSession();



    try {

      final res = await supa.auth.signUp(

        email: phoneEmail(cleanPhone),

        password: password,

        data: {

          'full_name': fullName,

          'phone': cleanPhone,

          'role': authRole, // auth uses volunteer/beneficiary etc.

          if (vType != null) 'volunteer_type': vType,

          if (photoUrl != null && photoUrl.isNotEmpty) 'photo_url': photoUrl,

          if (photoUrl != null && photoUrl.isNotEmpty) 'avatar_url': photoUrl,

        },

      );



      final userId = res.user?.id ?? 'local_${cleanPhone}';



      // Profiles table stores the REAL role (field_executive, volunteer, etc.)

      await supa.from('profiles').upsert({

        'id': userId,

        'phone': cleanPhone,

        'full_name': fullName,

        'role': profileRole, // ← real role, not 'volunteer'

        if (vType != null) 'volunteer_type': vType,

        if (photoUrl != null && photoUrl.isNotEmpty) 'photo_url': photoUrl,

        if (address != null && address.isNotEmpty) 'address': address,

        if (email != null && email.isNotEmpty) 'email': email,

      });



      // Restore coordinator/admin session immediately

      supa.auth.restoreSession();



      if (profileRole == 'beneficiary') {

        WhatsAppService.sendWelcome(phone: cleanPhone, fullName: fullName);

      }



      if (email != null && email.isNotEmpty) {

        EmailService.sendWelcomeCredentials(

          to: email,

          fullName: fullName,

          role: profileRole,

          phone: cleanPhone,

          password: password,

        );

      }



      registerLocalAccount(cleanPhone, password, fullName, profileRole, volunteerType: vType);

      return {'id': userId, 'phone': cleanPhone, 'full_name': fullName, 'role': profileRole, 'volunteer_type': vType};

    } catch (e) {

      // Restore session even on error

      supa.auth.restoreSession();

      // Last resort: local only

      final localId = 'local_${cleanPhone}';



      if (profileRole == 'beneficiary') {

        WhatsAppService.sendWelcome(phone: cleanPhone, fullName: fullName);

      }



      if (email != null && email.isNotEmpty) {

        EmailService.sendWelcomeCredentials(

          to: email,

          fullName: fullName,

          role: profileRole,

          phone: cleanPhone,

          password: password,

        );

      }

      registerLocalAccount(cleanPhone, password, fullName, profileRole, volunteerType: vType);

      return {'id': localId, 'phone': cleanPhone, 'full_name': fullName, 'role': profileRole, 'volunteer_type': vType};

    }

  }



  static Future<void> updateProfileAdmin({

    required String id,

    required String fullName,

    required String phone,

    String? email,

    required String role,

    String? volunteerType,

    String? photoUrl,

    String? address,

    bool isActive = true,

    String? newPassword,

    int? age,

    String? sex,

    String? bloodGroup,

    String? nomineeName,

    String? nomineePhone,

    String? nomineeRel,

    String? hospitalId,

    String? hospitalName,

    String? preferredArea,

  }) async {

    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');

    final normRole = role.toLowerCase().trim();

    final isStaff = normRole == 'volunteer' || normRole == 'field_executive' || normRole == 'field_exec' || normRole == 'field_executive_volunteer' || normRole == 'both';

    final isDual = isStaff && (normRole == 'field_executive_volunteer' || normRole == 'both' || volunteerType == 'both');

    final effectiveRole = isStaff

        ? (isDual ? 'field_executive_volunteer' : (volunteerType == 'salaried' ? 'field_executive' : (volunteerType == 'part_time' ? 'volunteer' : role)))

        : role;

    final effectiveVType = isStaff

        ? (isDual ? 'both' : (volunteerType ?? ((role == 'field_executive' || role == 'field_exec') ? 'salaried' : 'part_time')))

        : null;



    final hasNewPassword = newPassword != null && newPassword.trim().isNotEmpty;

    final invSessionId = hasNewPassword ? 'sess_inv_${DateTime.now().millisecondsSinceEpoch}' : null;



    // 1. Backend / Local DB update

    try {

      final updateData = <String, dynamic>{

        'full_name': fullName,

        'phone': cleanPhone,

        'role': effectiveRole,

        'is_active': isActive,

      };

      if (email != null && email.isNotEmpty) updateData['email'] = email;

      if (effectiveVType != null && effectiveVType.isNotEmpty) updateData['volunteer_type'] = effectiveVType;

      if (photoUrl != null && photoUrl.isNotEmpty) updateData['photo_url'] = photoUrl;

      if (address != null && address.isNotEmpty) updateData['address'] = address;

      if (hasNewPassword) {

        updateData['password'] = newPassword.trim();

        updateData['last_session_id'] = invSessionId;

      }

      if (nomineeName != null && nomineeName.isNotEmpty) updateData['nominee_name'] = nomineeName;

      if (nomineePhone != null && nomineePhone.isNotEmpty) updateData['nominee_phone'] = nomineePhone;

      if (nomineeRel != null && nomineeRel.isNotEmpty) updateData['nominee_relation'] = nomineeRel;

      if (isStaff) {
        updateData['hospital_id'] = (hospitalId != null && hospitalId.isNotEmpty) ? hospitalId : null;
        if (hospitalName != null) updateData['hospital_name'] = hospitalName;
      }

      try {
        await supa.from('profiles').update(updateData).eq('id', id);
      } catch (e) {
        debugPrint('[updateProfileAdmin] error updating by id: $e');
        if (cleanPhone.isNotEmpty) {
          try {
            await supa.from('profiles').update(updateData).eq('phone', cleanPhone);
          } catch (e2) {
            debugPrint('[updateProfileAdmin] error updating by phone: $e2');
          }
        }
      }
    } catch (e) {
      debugPrint('[updateProfileAdmin] general error: $e');
    }



    // 2. Role-specific table updates

    if (effectiveRole == 'beneficiary') {

      try {

        await supa.from('beneficiaries').upsert({

          'id': id,

          'sex': sex ?? 'Male',

          if (age != null) 'age': age,

          if (bloodGroup != null && bloodGroup.isNotEmpty) 'blood_group': bloodGroup,

        });

        if (nomineePhone != null && nomineePhone.length >= 10) {

          await supa.from('emergency_contacts').upsert({

            'beneficiary_id': id,

            'name': nomineeName ?? 'Nominee',

            'phone': nomineePhone,

            'relationship': nomineeRel ?? 'Family Member',

            'is_primary': true,

          });

        }

      } catch (_) {}

    } else if (isStaff) {

      final area = (preferredArea != null && preferredArea.isNotEmpty)

          ? preferredArea

          : (hospitalName != null && hospitalName.isNotEmpty

              ? hospitalName

              : (hospitalId != null && hospitalId.isNotEmpty

                  ? DataService.hospitalHubToCoverageArea(hospitalId)

                  : 'Coimbatore (General Pool)'));

      try {

        await supa.from('volunteers').upsert({

          'id': id,

          'volunteer_type': effectiveVType,

          'hospital_id': (hospitalId != null && hospitalId.isNotEmpty) ? hospitalId : null,

          'hospital_name': (hospitalName != null && hospitalName.isNotEmpty) ? hospitalName : null,

          if (area.isNotEmpty) 'preferred_area': area,

          'is_available': isActive,

        });

      } catch (_) {}



      try {

        final prefs = await SharedPreferences.getInstance();

        if (hospitalId != null && hospitalId.isNotEmpty) {

          await prefs.setString('saved_assigned_hospital_$cleanPhone', hospitalId);

        } else {

          await prefs.remove('saved_assigned_hospital_$cleanPhone');

        }

        if (hospitalName != null && hospitalName.isNotEmpty) {

          await prefs.setString('saved_assigned_hospital_name_$cleanPhone', hospitalName);

        } else {

          await prefs.remove('saved_assigned_hospital_name_$cleanPhone');

        }

        await prefs.setString('saved_assigned_coverage_area_$cleanPhone', area);

        await StaffService.saveStaffLocally(

          id: id,

          name: fullName,

          phone: cleanPhone,

          role: effectiveRole,

          volunteerType: effectiveVType,

          hospitalId: hospitalId,

          hospitalName: hospitalName,

          preferredArea: area,

        );

      } catch (_) {}

    }



    // 3. Update backend API as well

    try {

      final postPayload = <String, dynamic>{

        'id': id,

        'full_name': fullName,

        'phone': cleanPhone,

        'email': email,

        'role': effectiveRole,

        'address': address,

        'photo_url': photoUrl,

        'is_active': isActive ? 1 : 0,

        'nominee_name': nomineeName,

        'nominee_phone': nomineePhone,

        'nominee_relation': nomineeRel,

      };

      if (effectiveVType != null && effectiveVType.isNotEmpty) {

        postPayload['volunteer_type'] = effectiveVType;

      }

      if (isStaff) {

        if (hospitalId != null && hospitalId.isNotEmpty) postPayload['hospital_id'] = hospitalId;

        if (hospitalName != null && hospitalName.isNotEmpty) postPayload['hospital_name'] = hospitalName;

      }

      if (hasNewPassword) {

        postPayload['password'] = newPassword.trim();

        postPayload['last_session_id'] = invSessionId;

      }

      await Api.post('/profiles', postPayload);

    } catch (_) {}



    // 4. If newPassword is provided, ensure robust sync across all backends and caches

    if (hasNewPassword) {

      await resetPasswordAdmin(

        userId: id,

        phone: cleanPhone,

        newPassword: newPassword.trim(),

      );

    }

  }



  static Future<void> resetPasswordAdmin({

    required String userId,

    required String phone,

    required String newPassword,

  }) async {

    var cleanPhone = phone.replaceAll(RegExp(r'\D'), '');

    if (cleanPhone.length == 12 && cleanPhone.startsWith('91')) {

      cleanPhone = cleanPhone.substring(2);

    } else if (cleanPhone.length == 11 && cleanPhone.startsWith('0')) {

      cleanPhone = cleanPhone.substring(1);

    }

    final cleanPassword = newPassword.trim();

    if (cleanPassword.length < 6) {

      throw Exception('Password must be at least 6 characters long.');

    }



    final invSessionId = 'sess_inv_${DateTime.now().millisecondsSinceEpoch}';



    // 1. Direct MySQL update via dedicated /auth/update_password

    try {

      await Api.post('/auth/update_password', {

        if (userId.isNotEmpty) 'id': userId,

        if (cleanPhone.isNotEmpty) 'phone': cleanPhone,

        'password': cleanPassword,

        'last_session_id': invSessionId,

      });

    } catch (_) {}



    // 2. Direct profiles table update by both id and phone

    try {

      if (userId.isNotEmpty) {

        await supa.from('profiles').update({

          'password': cleanPassword,

          'last_session_id': invSessionId,

        }).eq('id', userId);

      }

      if (cleanPhone.isNotEmpty) {

        await supa.from('profiles').update({

          'password': cleanPassword,

          'last_session_id': invSessionId,

        }).eq('phone', cleanPhone);

      }

    } catch (_) {}



    // 3. Update local auth mock & SharedPreferences cache so current device knows immediately

    if (cleanPhone.isNotEmpty) {

      if (_registeredLocalAccounts.containsKey(cleanPhone)) {

        final old = _registeredLocalAccounts[cleanPhone]!;

        _registeredLocalAccounts[cleanPhone] = (old.$1, old.$2, cleanPassword, old.$4);

      }

      try {

        final prefs = await SharedPreferences.getInstance();

        final mapStr = prefs.getString('registered_local_accounts_map') ?? prefs.getString('registered_nominees_map');

        if (mapStr != null && mapStr.isNotEmpty) {

          final decoded = Map<String, dynamic>.from(jsonDecode(mapStr) as Map);

          if (decoded.containsKey(cleanPhone)) {

            final existing = Map<String, dynamic>.from(decoded[cleanPhone] as Map);

            existing['pwd'] = cleanPassword;

            decoded[cleanPhone] = existing;

            await prefs.setString('registered_local_accounts_map', jsonEncode(decoded));

          }

        }

      } catch (_) {}

    }



    // Invalidate API and local cache to ensure fresh data

    Api.invalidateCache();

    DataService.clearLocalCache();

  }



  static Future<void> signUp({

    required String phone,

    required String password,

    required String fullName,

    String role = 'beneficiary',

    String? volunteerType,

    String? photoUrl,

    String? email,

  }) async {

    final isFieldExec = role == 'field_executive' || volunteerType == 'salaried';

    final cleanRole = isFieldExec ? 'volunteer' : role;

    final vType = isFieldExec ? 'salaried' : (role == 'volunteer' ? (volunteerType ?? 'part_time') : null);



    final cleanP = phone.replaceAll(RegExp(r'\D'), '');

    String userId = 'user_${cleanP}_${DateTime.now().millisecondsSinceEpoch}';



    registerLocalAccount(phone, password, fullName, cleanRole, volunteerType: vType);



    try {

      final res = await supa.auth.signUp(

        email: phoneEmail(phone),

        password: password,

        data: {

          'full_name': fullName,

          'phone': phone,

          'role': cleanRole,

          'volunteer_type': vType,

          if (email != null && email.isNotEmpty) 'email': email,

          if (photoUrl != null) 'photo_url': photoUrl,

          if (photoUrl != null) 'avatar_url': photoUrl,

        },

      ).timeout(const Duration(seconds: 2));

      if (res.user != null) {

        userId = res.user!.id;

      }

    } catch (e) {

      debugPrint('supa.auth.signUp timeout or fallback: $e');

    }



    _demoSessionProfile = Profile(

      id: userId,

      role: cleanRole,

      fullName: fullName,

      phone: phone,

      volunteerType: vType,

      photoUrl: photoUrl,

    );



    if (photoUrl != null && photoUrl.isNotEmpty) {

      try {

        final prefs = await SharedPreferences.getInstance();

        await prefs.setString('saved_profile_photo_url', photoUrl);

        await prefs.setString('saved_profile_photo_current', photoUrl);

        if (cleanP.isNotEmpty) {

          await prefs.setString('saved_profile_photo_$cleanP', photoUrl);

        }

      } catch (_) {}

    }



    unawaited(_backgroundProfileSync(

      userId: userId,

      phone: phone,

      cleanP: cleanP,

      fullName: fullName,

      cleanRole: cleanRole,

      photoUrl: photoUrl,

      email: email,

      vType: vType,

    ));



    await recordNewSession(userId, phone);

  }



  static Future<void> _backgroundProfileSync({

    required String userId,

    required String phone,

    required String cleanP,

    required String fullName,

    required String cleanRole,

    String? photoUrl,

    String? email,

    String? vType,

  }) async {

    try {

      await supa.from('profiles').upsert({

        'id': userId,

        'full_name': fullName,

        'phone': phone,

        'role': cleanRole,

        if (photoUrl != null) 'photo_url': photoUrl,

        if (photoUrl != null) 'avatar_url': photoUrl,

      }).timeout(const Duration(seconds: 3));

      if (cleanRole == 'beneficiary') {

        await supa.from('beneficiaries').upsert({

          'id': userId,

          'membership_status': 'active',

        }).timeout(const Duration(seconds: 3));

      }

    } catch (_) {}



    try {

      await Api.post('/profiles', {

        'id': userId,

        'full_name': fullName,

        'phone': cleanP,

        'email': email,

        'role': cleanRole,

        'photo_url': photoUrl,

      });

    } catch (_) {}



    if (cleanRole == 'beneficiary') {

      WhatsAppService.sendWelcome(phone: cleanP, fullName: fullName);

    }

  }



  static Profile? _demoSessionProfile;



  static final Map<String, (String role, String name, String password, String? volunteerType)> _registeredLocalAccounts = {};

  static Map<String, (String role, String name, String password, String? volunteerType)> get registeredLocalAccounts =>

      Map.unmodifiable(_registeredLocalAccounts);



  static void registerLocalAccount(String phone, String password, String name, String role, {String? volunteerType, String? hospitalId, String? hospitalName}) {

    final clean = phone.replaceAll(RegExp(r'\D'), '');

    if (clean.isNotEmpty) {

      _registeredLocalAccounts[clean] = (role, name, password.isEmpty ? '123456' : password, volunteerType);

      try {

        SharedPreferences.getInstance().then((prefs) {

          final map = <String, dynamic>{};

          _registeredLocalAccounts.forEach((k, v) {

            map[k] = {'role': v.$1, 'name': v.$2, 'pwd': v.$3, 'vtype': v.$4};

          });

          prefs.setString('registered_local_accounts_map', jsonEncode(map));

          if (hospitalId != null) prefs.setString('saved_assigned_hospital_$clean', hospitalId);

          if (hospitalName != null) prefs.setString('saved_assigned_hospital_name_$clean', hospitalName);

        });

      } catch (_) {}

    }

  }



  static Future<String> requestPasswordResetOtp(String phoneOrEmail, {String? email}) async {

    final clean = phoneOrEmail.replaceAll(RegExp(r'\D'), '');

    final targetEmail = (email != null && email.trim().isNotEmpty) ? email.trim() : (phoneOrEmail.contains('@') ? phoneOrEmail.trim() : '');

    try {

      final res = await Api.post('/auth/forgot_password', {

        'email': targetEmail,

        'identifier': targetEmail.isNotEmpty ? targetEmail : phoneOrEmail.trim(),

        'phone': clean.isNotEmpty ? clean : phoneOrEmail.trim(),

      });

      if (res is Map && res['success'] == true) {

        return (res['masked_email'] ?? res['email'] ?? 'your email').toString();

      } else if (res is Map && res['error'] != null) {

        throw Exception(res['error']);

      }

      throw Exception('Failed to send OTP. Please check your details.');

    } catch (e) {

      rethrow;

    }

  }



  static Future<bool> resetPasswordWithOtp({

    required String phoneOrEmail,

    String? email,

    required String otp,

    required String newPassword,

  }) async {

    final clean = phoneOrEmail.replaceAll(RegExp(r'\D'), '');

    final targetEmail = (email != null && email.trim().isNotEmpty) ? email.trim() : (phoneOrEmail.contains('@') ? phoneOrEmail.trim() : '');

    try {

      final res = await Api.post('/auth/reset_password', {

        'email': targetEmail,

        'identifier': targetEmail.isNotEmpty ? targetEmail : phoneOrEmail.trim(),

        'phone': clean.isNotEmpty ? clean : phoneOrEmail.trim(),

        'otp': otp.trim(),

        'new_password': newPassword.trim(),

      });

      if (res is Map && res['success'] == true) {

        final cleanPass = newPassword.trim();

        if (clean.isNotEmpty && _registeredLocalAccounts.containsKey(clean)) {

          final old = _registeredLocalAccounts[clean]!;

          _registeredLocalAccounts[clean] = (old.$1, old.$2, cleanPass, old.$4);

        }

        try {

          final prefs = await SharedPreferences.getInstance();

          final mapStr = prefs.getString('registered_local_accounts_map') ?? prefs.getString('registered_nominees_map');

          if (mapStr != null && mapStr.isNotEmpty) {

            final decoded = Map<String, dynamic>.from(jsonDecode(mapStr) as Map);

            if (clean.isNotEmpty && decoded.containsKey(clean)) {

              final existing = Map<String, dynamic>.from(decoded[clean] as Map);

              existing['pwd'] = cleanPass;

              decoded[clean] = existing;

              await prefs.setString('registered_local_accounts_map', jsonEncode(decoded));

            }

          }

        } catch (_) {}

        return true;

      } else if (res is Map && res['error'] != null) {

        throw Exception(res['error']);

      }

      return false;

    } catch (e) {

      rethrow;

    }

  }



  static Future<bool> changePassword(String newPassword) async {

    final u = supa.auth.currentUser;

    final demoProf = _demoSessionProfile;

    final phone = (demoProf?.phone ?? u?.userMetadata?['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

    final userId = u?.id ?? demoProf?.id;

    final newSessionId = 'sess_${DateTime.now().millisecondsSinceEpoch}_$phone';



    // 1. Update Backend via API / rest endpoint

    try {

      if (phone.isNotEmpty) {

        await Api.post('/auth/update_password', {

          'phone': phone,

          'password': newPassword,

          'last_session_id': newSessionId,

        });

      }

    } catch (_) {}



    // 2. Update Backend profiles table directly

    try {

      if (userId != null) {

        await supa.from('profiles').update({'password': newPassword, 'last_session_id': newSessionId}).eq('id', userId);

      }

      if (phone.isNotEmpty) {

        await supa.from('profiles').update({'password': newPassword, 'last_session_id': newSessionId}).eq('phone', phone);

      }

    } catch (_) {}



    if (userId != null && phone.isNotEmpty) {

      await recordNewSession(userId, phone);

    }



    // 3. Update local auth mock if any

    if (phone.isNotEmpty && _registeredLocalAccounts.containsKey(phone)) {

      final old = _registeredLocalAccounts[phone]!;

      _registeredLocalAccounts[phone] = (old.$1, old.$2, newPassword, old.$4);

    }

    return true;

  }



  static void registerLocalNominee(String phone, String password, String name) {

    registerLocalAccount(phone, '123456', name, 'nominee');

  }



  static Future<void> loadLocalAccounts() async {

    _registeredLocalAccounts['7896541230'] = ('nominee', 'Nominee User', '123456', null);

    try {

      final prefs = await SharedPreferences.getInstance();

      final str = prefs.getString('registered_local_accounts_map') ?? prefs.getString('registered_nominees_map');

      if (str != null && str.isNotEmpty) {

        final decoded = jsonDecode(str) as Map<String, dynamic>;

        decoded.forEach((k, v) {

          if (v is Map) {

            final role = v['role']?.toString() ?? 'nominee';

            final pwd = (role == 'nominee') ? '123456' : (v['pwd']?.toString() ?? '123456');

            _registeredLocalAccounts[k] = (

              role,

              v['name']?.toString() ?? 'User',

              pwd,

              v['vtype']?.toString(),

            );

          }

        });

      }

    } catch (_) {}

  }



  static Future<void> signIn(String phone, String password) async {

    final rawInput = phone.trim();

    final isEmail = rawInput.contains('@');

    final isBeneficiaryCode = rawInput.toUpperCase().startsWith('BEN');

    final isUserId = rawInput.startsWith('user_');

    final isUsername = RegExp(r'[a-zA-Z]').hasMatch(rawInput);



    var clean = rawInput;

    if (!isEmail && !isBeneficiaryCode && !isUserId && !isUsername) {

      clean = rawInput.replaceAll(RegExp(r'\D'), '');

      if (clean.length == 12 && clean.startsWith('91')) {

        clean = clean.substring(2);

      } else if (clean.length == 11 && clean.startsWith('0')) {

        clean = clean.substring(1);

      } else if (clean.length > 10) {

        clean = clean.substring(0, 10);

      }

    }

    final cleanPassword = password.trim();

    await signOut();

    _cachedMyProfile = null;

    _demoSessionProfile = null;

    DataService.clearLocalCache();

    DataService._cachedEmergencyContacts.clear();



    if (clean.isEmpty || cleanPassword.isEmpty) {

      throw Exception('Please enter valid mobile number and password.');

    }



    // 1. Try Backend Auth (MySQL via REST API)

    String? backendAuthError;

    try {

      final res = await supa.auth

          .signInWithPassword(email: (isEmail || isUsername) ? clean : phoneEmail(clean), phone: clean, password: cleanPassword)

          .timeout(const Duration(seconds: 15));

      _demoSessionProfile = null;

      _cachedMyProfile = null;

      final userId = res.user?.id ?? (isBeneficiaryCode || isEmail ? 'user_${DateTime.now().millisecondsSinceEpoch}' : 'user_$clean');

      final sessionPhone = res.user?.phone ?? clean;

      await recordNewSession(userId, sessionPhone);

      return;

    } catch (e) {

      final err = e.toString().replaceAll('Exception:', '').trim();

      final lower = err.toLowerCase();

      if (lower.contains('incorrect') || lower.contains('password') || lower.contains('invalid') || lower.contains('credential')) {

        backendAuthError = 'Incorrect password or credentials. Please check and try again.';

      } else {

        backendAuthError = err;

      }

    }



    // 2. Direct Profile query fallback to check MySQL / Profiles table

    try {

      var query = supa.from('profiles').select();

      if (isEmail) {

        query = query.eq('email', clean);

      } else {

        query = query.eq('phone', clean);

      }

      final prof = await query.maybeSingle().timeout(const Duration(seconds: 10));



      if (prof != null) {

        final role = (prof['role'] ?? 'beneficiary').toString();

        final dbPass = prof['password']?.toString();

        final isMatch = (dbPass != null && dbPass.isNotEmpty)

            ? (cleanPassword == dbPass)

            : (cleanPassword == '123456');



        if (isMatch) {

          final name = (prof['full_name'] ?? 'User').toString();

          final userPhone = prof['phone']?.toString() ?? clean;

          _demoSessionProfile = Profile(

            id: prof['id']?.toString() ?? 'user_$clean',

            role: role,

            fullName: name,

            phone: userPhone,

            email: prof['email']?.toString(),

            address: prof['address']?.toString(),

            volunteerType: prof['volunteer_type']?.toString(),

            photoUrl: prof['photo_url']?.toString(),

            hospitalId: prof['hospital_id']?.toString(),

            hospitalName: prof['hospital_name']?.toString(),

          );

          _cachedMyProfile = null;

          await recordNewSession(prof['id']?.toString() ?? 'user_$clean', userPhone);

          return;

        } else {

          throw Exception('Incorrect password. Please check your password and try again.');

        }

      }

    } catch (e) {

      final err = e.toString().replaceAll('Exception:', '').trim();

      if (err.toLowerCase().contains('password') || err.toLowerCase().contains('incorrect')) rethrow;

    }



    // 3. Check emergency contacts (Nominee fallback - STRICT PASSWORD CHECK)

    try {

      final ec = await supa

          .from('emergency_contacts')

          .select()

          .eq('phone', clean)

          .maybeSingle()

          .timeout(const Duration(seconds: 4));

      if (ec != null) {

        final dbPass = ec['password']?.toString();

        final isMatch = (dbPass != null && dbPass.isNotEmpty)

            ? (cleanPassword == dbPass)

            : (cleanPassword == '123456');



        if (isMatch) {

          final nomName = ec['name']?.toString() ?? 'Nominee User';

          _demoSessionProfile = Profile(

            id: 'nominee_$clean',

            role: 'nominee',

            fullName: nomName.contains('Nominee') ? nomName : '$nomName (Nominee)',

            phone: clean,

          );

          _cachedMyProfile = null;

          return;

        } else {

          throw Exception('Incorrect password. Please check your password and try again.');

        }

      }

    } catch (e) {

      final err = e.toString().replaceAll('Exception:', '').trim();

      if (err.toLowerCase().contains('password') || err.toLowerCase().contains('incorrect')) rethrow;

    }



    // 4. Check registered local accounts

    if (_registeredLocalAccounts.containsKey(clean)) {

      final acc = _registeredLocalAccounts[clean]!;

      final expectedPwd = acc.$3;

      final isMatch = (expectedPwd.isNotEmpty)

          ? (cleanPassword == expectedPwd)

          : (cleanPassword == '123456');



      if (isMatch) {

        _demoSessionProfile = Profile(

          id: 'local_$clean',

          role: acc.$1,

          fullName: acc.$2,

          phone: clean,

          volunteerType: acc.$4,

        );

        _cachedMyProfile = null;

        return;

      } else {

        throw Exception('Incorrect password. Please check your password and try again.');

      }

    }



    if (backendAuthError?.isNotEmpty == true) {

      throw Exception(backendAuthError);

    }

    throw Exception('This mobile number is not registered. Please register first.');

  }



  static DateTime? _lastMyProfileFetch;

  static Profile? _cachedMyProfile;



  static Future<Profile?> myProfile() => getProfile();



  static Profile? get currentProfileSync {

    if (_demoSessionProfile != null) return _demoSessionProfile;

    if (_cachedMyProfile != null) return _cachedMyProfile;

    final u = supa.auth.currentUser;

    if (u != null) {

      final meta = u.userMetadata;

      final role = (meta['role'] ?? '').toString();

      if (role.isNotEmpty) {

        return Profile(

          id: u.id,

          role: role,

          fullName: (meta['full_name'] ?? meta['name'] ?? u.phone ?? 'User').toString(),

          phone: (meta['phone'] ?? u.phone ?? '').toString(),

          email: u.email,

          volunteerType: meta['volunteer_type']?.toString(),

          hospitalId: meta['hospital_id']?.toString(),

          hospitalName: meta['hospital_name']?.toString(),

        );

      }

    }

    return null;

  }



  static Future<Profile?> getProfile() async {

    if (_demoSessionProfile != null) {

      return _demoSessionProfile;

    }

    final u = supa.auth.currentUser;

    if (u == null) return null;



    if (_cachedMyProfile != null &&

        _cachedMyProfile!.id == u.id &&

        _lastMyProfileFetch != null &&

        DateTime.now().difference(_lastMyProfileFetch!).inSeconds < 10) {

      return _cachedMyProfile;

    }



    try {

      final j = await supa.from('profiles').select().eq('id', u.id).maybeSingle();

      final Profile p;

      if (j == null) {

        final meta = u.userMetadata;

        final fullName = (meta['full_name'] ?? meta['name'] ?? u.email?.split('@').first ?? 'User').toString();

        final role = (meta['role'] ?? 'beneficiary').toString();

        final vType = meta['volunteer_type']?.toString();

        p = Profile(

          id: u.id,

          role: role,

          fullName: fullName.isNotEmpty ? fullName : 'User',

          phone: meta['phone']?.toString() ?? u.phone,

          email: u.email,

          volunteerType: vType,

        );

      } else {

        p = Profile.fromJson(j);

      }



      String? photo = p.photoUrl;

      final cleanP = (p.phone ?? '').replaceAll(RegExp(r'\D'), '');

      String? hospId = p.hospitalId;

      String? hospName = p.hospitalName;

      String? email = p.email;

      String? addr = p.address;



      try {

        final prefs = await SharedPreferences.getInstance();

        final savedPhoto = (cleanP.isNotEmpty ? prefs.getString('saved_profile_photo_$cleanP') : null) ??

            prefs.getString('saved_profile_photo_url') ??

            prefs.getString('saved_profile_photo_current');

        if (savedPhoto != null && savedPhoto.isNotEmpty) {

          photo = savedPhoto;

        }



        final savedEmail = (cleanP.isNotEmpty ? prefs.getString('saved_profile_email_$cleanP') : null) ??

            prefs.getString('saved_profile_email');

        if (savedEmail != null && savedEmail.isNotEmpty && (email == null || email.isEmpty)) {

          email = savedEmail;

        }



        final savedAddr = prefs.getString('saved_profile_address');

        if (savedAddr != null && savedAddr.isNotEmpty && (addr == null || addr.isEmpty)) {

          addr = savedAddr;

        }



        if (cleanP.isNotEmpty) {

          hospId ??= prefs.getString('saved_assigned_hospital_$cleanP');

          hospName ??= prefs.getString('saved_assigned_hospital_name_$cleanP');

        }

      } catch (_) {}



      final normRole = p.role.toLowerCase().trim();

      final isStaffRole = normRole == 'volunteer' || normRole == 'field_executive' || normRole == 'field_exec' || normRole == 'field_executive_volunteer' || normRole == 'both' || p.volunteerType == 'salaried';

      if (isStaffRole) {

        try {

          final vRow = await supa.from('volunteers').select('hospital_id, hospital_name').eq('id', u.id).maybeSingle();

          if (vRow != null) {

            if (vRow['hospital_id'] != null && vRow['hospital_id'].toString().isNotEmpty) {

              hospId = vRow['hospital_id']?.toString();

            }

            if (vRow['hospital_name'] != null && vRow['hospital_name'].toString().isNotEmpty) {

              hospName = vRow['hospital_name']?.toString();

            }

          }

          if ((hospName == null || hospName.isEmpty) && hospId != null && hospId.isNotEmpty) {

            final allH = await DataService.hospitals();

            final ids = hospId.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

            final matches = allH.where((h) => ids.contains(h.id) || ids.contains(h.name.toLowerCase())).map((h) => h.name).toSet().toList();

            if (matches.isNotEmpty) {

              hospName = matches.join(', ');

            }

          }

        } catch (_) {}

      }



      final prof = p;

      final name = prof.fullName;

      final role = prof.role;



      _lastMyProfileFetch = DateTime.now();

      _cachedMyProfile = Profile(

        id: prof.id,

        role: role,

        fullName: name,

        phone: prof.phone,

        email: email,

        address: addr,

        volunteerType: prof.volunteerType,

        photoUrl: photo,

        hospitalId: hospId,

        hospitalName: hospName,

      );

      return _cachedMyProfile;

    } catch (_) {

      final meta = u.userMetadata;

      final fullName = (meta['full_name'] ?? meta['name'] ?? u.email?.split('@').first ?? 'User').toString();

      final role = (meta['role'] ?? 'beneficiary').toString();

      return Profile(

        id: u.id,

        role: role,

        fullName: fullName.isNotEmpty ? fullName : 'User',

        phone: meta['phone']?.toString() ?? u.phone,

        email: u.email,

      );

    }

  }



  static final Map<String, Profile> _cachedProfilesById = {};



  static Future<Profile?> getProfileById(String id) async {

    if (id.isEmpty) return null;

    if (_cachedProfilesById.containsKey(id)) return _cachedProfilesById[id];

    try {

      var j = await supa.from('profiles').select().eq('id', id).maybeSingle();

      if (j == null) {

        j = await supa.from('profiles').select().eq('phone', id).maybeSingle();

      }

      if (j != null) {

        final p = Profile.fromJson(j);

        _cachedProfilesById[id] = p;

        return p;

      }

    } catch (_) {}

    return null;

  }



  /// OTP login

  static Future<void> sendOtp(String phone) async {

    final clean = phone.replaceAll(RegExp(r'\D'), '');

    await loadLocalAccounts();

    _registeredLocalAccounts[clean] = ('beneficiary', 'Beneficiary ($clean)', '123456', null);

  }



  static Future<void> verifyOtp(String phone, String token) async {

    final clean = phone.replaceAll(RegExp(r'\D'), '');

    _demoSessionProfile = Profile(

      id: 'local_$clean',

      role: 'beneficiary',

      fullName: 'Beneficiary ($clean)',

      phone: clean,

    );

  }



  static Future<void> signInWithGoogle() async {

    _demoSessionProfile = Profile(

      id: 'google_user_demo',

      role: 'beneficiary',

      fullName: 'Google User',

      phone: '9876543210',

    );

  }

}



/// ─────────────────────── DATA ───────────────────────

class DataService {

  static final Map<String, List<Map<String, dynamic>>> _cachedEmergencyContacts = {

    'ben_8870004020': [

      {

        'id': 'contact_demo_1',

        'name': 'Karthik A.',

        'phone': '9000000008',

        'relationship': 'Son / Emergency Contact',

        'priority': 1,

      }

    ],

    '8870004020': [

      {

        'id': 'contact_demo_1',

        'name': 'Karthik A.',

        'phone': '9000000008',

        'relationship': 'Son / Emergency Contact',

        'priority': 1,

      }

    ]

  };



  static Future<List<Hospital>> hospitals() async {

    return HospitalService.fetchAllHospitals(activeOnly: true);

  }



  /// Automatically converts a Hospital Hub (e.g. KMCH) to its primary Coverage Area (e.g. Peelamedu & Avinashi Road)

  static String hospitalHubToCoverageArea(String? hospitalId, [String? hospitalName]) {

    final hId = (hospitalId ?? '').toLowerCase().trim();

    final hName = (hospitalName ?? '').toLowerCase().trim();



    // KMCH (Kovai Medical Center and Hospital - Avinashi Road / Peelamedu)

    if (hId.contains('kmch') || hName.contains('kmch') || hName.contains('kovai medical')) {

      return 'Peelamedu & Avinashi Road';

    }

    // PSG Hospitals (Peelamedu / Avinashi Road)

    if (hId.contains('psg') || hName.contains('psg')) {

      return 'Peelamedu & Avinashi Road';

    }

    // GKNM Hospital (Pappanaickenpalayam)

    if (hId.contains('gknm') || hName.contains('gknm')) {

      return 'Pappanaickenpalayam & PN Palayam';

    }

    // Sri Ramakrishna Hospital (Siddhapudur / Gandhipuram)

    if (hId.contains('srirama') || hId.contains('ramakrishna') || hName.contains('ramakrishna')) {

      return 'Siddhapudur & Gandhipuram';

    }

    // Ganga Hospital (Mettupalayam Road / Saibaba Colony)

    if (hId.contains('ganga') || hName.contains('ganga')) {

      return 'Mettupalayam Road & Saibaba Colony';

    }

    // Royal Care Hospital (Neelambur)

    if (hId.contains('royal') || hName.contains('royal')) {

      return 'Neelambur & Avinashi Road';

    }

    if (hName.contains('avinashi') || hName.contains('peelamedu')) {

      return 'Peelamedu & Avinashi Road';

    }

    if (hName.contains('gandhipuram')) {

      return 'Gandhipuram';

    }

    if (hName.contains('rs puram') || hName.contains('r.s. puram')) {

      return 'RS Puram';

    }

    if (hName.isNotEmpty) {

      final clean = hName.replaceAll(RegExp(r'\(.*?\)|Hospital', caseSensitive: false), '').trim();

      return clean.isNotEmpty ? clean : 'Peelamedu & Avinashi Road';

    }

    return 'Peelamedu & Avinashi Road';

  }



  static final Map<String, dynamic> _localBeneficiaryData = {};



  static void clearLocalCache() {

    _localBeneficiaryData.clear();

  }



  static Future<Beneficiary?> myBeneficiary({bool requireSuccessfulFetch = false}) async {

    final userId = AuthService.currentUserId;

    if (_localBeneficiaryData.isEmpty) {

      try {

        final prefs = await SharedPreferences.getInstance();

        final savedStr = prefs.getString('saved_beneficiary_json');

        if (savedStr != null && savedStr.isNotEmpty) {

          final decoded = jsonDecode(savedStr) as Map<String, dynamic>;

          _localBeneficiaryData.addAll(decoded);

        }

      } catch (_) {}

    }



    try {

      final j =

          await supa.from('beneficiaries').select().eq('id', userId).maybeSingle();

      if (j != null) {

        final merged = Map<String, dynamic>.from(j);

        if (_localBeneficiaryData.isNotEmpty) {

          merged.addAll(_localBeneficiaryData);

        }

        return Beneficiary.fromJson(merged);

      }

    } catch (_) {

      if (requireSuccessfulFetch) rethrow;

    }



    if (_localBeneficiaryData.isNotEmpty) {

      return Beneficiary.fromJson({

        'id': userId,

        ..._localBeneficiaryData,

      });

    }



    return null;

  }



  static final Map<String, String> _globalUserPhotos = {};



  static Future<void> saveBeneficiary(Map<String, dynamic> data) async {

    _localBeneficiaryData.addAll(data);

    try {

      final prefs = await SharedPreferences.getInstance();

      await prefs.setString('saved_beneficiary_json', jsonEncode(_localBeneficiaryData));

    } catch (_) {}



    try {

      final userId = AuthService.currentUserId;

      await supa.from('beneficiaries').upsert({

        'id': userId,

        ...data,

      });

    } catch (_) {}

  }



  static Future<void> saveProfile(Map<String, dynamic> data) async {

    final photo = data['photo_url']?.toString() ?? data['avatar_url']?.toString();

    final newEmail = data['email']?.toString();

    if (AuthService._demoSessionProfile != null) {

      AuthService._demoSessionProfile = Profile(

        id: AuthService._demoSessionProfile!.id,

        role: AuthService._demoSessionProfile!.role,

        fullName: (data['full_name'] ?? AuthService._demoSessionProfile!.fullName).toString(),

        phone: data['phone']?.toString() ?? AuthService._demoSessionProfile!.phone,

        email: newEmail ?? AuthService._demoSessionProfile!.email,

        address: data['address']?.toString() ?? AuthService._demoSessionProfile!.address,

        volunteerType: AuthService._demoSessionProfile!.volunteerType,

        photoUrl: photo ?? AuthService._demoSessionProfile!.photoUrl,

      );

    }

    if (AuthService._cachedMyProfile != null) {

      AuthService._cachedMyProfile = Profile(

        id: AuthService._cachedMyProfile!.id,

        role: AuthService._cachedMyProfile!.role,

        fullName: (data['full_name'] ?? AuthService._cachedMyProfile!.fullName).toString(),

        phone: data['phone']?.toString() ?? AuthService._cachedMyProfile!.phone,

        email: newEmail ?? AuthService._cachedMyProfile!.email,

        address: data['address']?.toString() ?? AuthService._cachedMyProfile!.address,

        volunteerType: AuthService._cachedMyProfile!.volunteerType,

        photoUrl: photo ?? AuthService._cachedMyProfile!.photoUrl,

        hospitalId: AuthService._cachedMyProfile!.hospitalId,

        hospitalName: AuthService._cachedMyProfile!.hospitalName,

      );

    }

    AuthService._lastMyProfileFetch = null;

    try {

      final prefs = await SharedPreferences.getInstance();

      if (data['address'] != null) {

        await prefs.setString('saved_profile_address', data['address'].toString());

      }

      if (data['email'] != null) {

        final em = data['email'].toString().trim();

        await prefs.setString('saved_profile_email', em);

        final phone = (AuthService._demoSessionProfile?.phone ?? data['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

        if (phone.isNotEmpty) {

          await prefs.setString('saved_profile_email_$phone', em);

        }

      }

      if (photo != null) {

        await prefs.setString('saved_profile_photo_url', photo);

        await prefs.setString('saved_profile_photo_current', photo);

        final phone = (AuthService._demoSessionProfile?.phone ?? data['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

        if (phone.isNotEmpty) {

          await prefs.setString('saved_profile_photo_$phone', photo);

        }

      }

    } catch (_) {}

    try {

      final phone = (AuthService._demoSessionProfile?.phone ?? data['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

      final userId = supa.auth.currentUser?.id ?? AuthService._demoSessionProfile?.id;

      final dbData = Map<String, dynamic>.from(data);

      if (photo != null && photo.length > 2000 && photo.startsWith('data:')) {

        dbData.remove('photo_url');

        dbData.remove('avatar_url');

      }

      if (dbData.isNotEmpty) {

        if (userId != null && userId.isNotEmpty) {

          await supa.from('profiles').update(dbData).eq('id', userId);

        }

        if (phone.isNotEmpty) {

          await supa.from('profiles').update(dbData).eq('phone', phone);

        }

      }

    } catch (_) {}

  }



  static final Map<String, Map<String, dynamic>> _cachedRatings = {};

  static final List<Map<String, dynamic>> _adminAuditNotes = [];



  static Future<void> saveAdminAuditNote(String note) async {

    _adminAuditNotes.insert(0, {

      'id': 'note_${DateTime.now().millisecondsSinceEpoch}',

      'author': 'Admin',

      'note': note,

      'created_at': DateTime.now().toIso8601String(),

    });

  }



  static List<Map<String, dynamic>> getAdminAuditNotes() {

    return List<Map<String, dynamic>>.from(_adminAuditNotes);

  }



  static final List<Map<String, dynamic>> _localRatings = [];



  static Future<void> saveCaseRating({

    required String caseId,

    required String volunteerId,

    required double rating,

    required String feedback,

    String? volunteerName,

    String? beneficiaryName,

    String? hospitalName,

  }) async {

    final cleanVolId = volunteerId.trim();

    final currentBenId = AuthService.currentUserId;



    final ratingMap = <String, dynamic>{

      'case_id': caseId,

      'volunteer_id': cleanVolId,

      'rating': rating,

      'feedback': feedback,

      'volunteer_name': (volunteerName != null && volunteerName.isNotEmpty && volunteerName != 'None') ? volunteerName : 'Assigned Care Team',

      'beneficiary_name': (beneficiaryName != null && beneficiaryName.isNotEmpty && beneficiaryName != 'None') ? beneficiaryName : 'Viswanath',

      'beneficiary_id': currentBenId,

      'hospital': (hospitalName != null && hospitalName.isNotEmpty && hospitalName != 'None') ? hospitalName : 'PSG Hospitals',

      'created_at': DateTime.now().toIso8601String(),

    };



    // 1. In-memory cache

    _localRatings.removeWhere((r) => r['case_id'] == caseId);

    _localRatings.insert(0, ratingMap);



    // 2. SharedPreferences persistence

    try {

      final prefs = await SharedPreferences.getInstance();

      final existingJson = prefs.getString('local_case_ratings_list') ?? '[]';

      final list = (jsonDecode(existingJson) as List).cast<Map<String, dynamic>>().toList();

      list.removeWhere((r) => r['case_id'] == caseId);

      list.insert(0, ratingMap);

      await prefs.setString('local_case_ratings_list', jsonEncode(list));

    } catch (_) {}



    // 3. Backend persistence

    try {

      await supa.from('case_ratings').upsert(ratingMap);

    } catch (_) {

      try {

        final fallbackMap = Map<String, dynamic>.from(ratingMap)..remove('volunteer_id');

        await supa.from('case_ratings').upsert(fallbackMap);

      } catch (_) {}

    }

  }



  static Future<Map<String, dynamic>?> getCaseRating(String caseId) async {

    // 1. In-memory

    for (final r in _localRatings) {

      if (r['case_id'] == caseId) return r;

    }

    // 2. SharedPreferences

    try {

      final prefs = await SharedPreferences.getInstance();

      final existingJson = prefs.getString('local_case_ratings_list') ?? '[]';

      final list = (jsonDecode(existingJson) as List).cast<Map<String, dynamic>>();

      for (final r in list) {

        if (r['case_id'] == caseId) return r;

      }

    } catch (_) {}

    // 3. Backend DB

    try {

      final res = await supa.from('case_ratings').select().eq('case_id', caseId).maybeSingle();

      if (res != null) {

        return Map<String, dynamic>.from(res);

      }

    } catch (_) {}

    return null;

  }



  static Future<Map<String, dynamic>> getVolunteerRatingStats(String volunteerId) async {

    double total = 0;

    int count = 0;

    final List<Map<String, dynamic>> reviews = [];

    final Set<String> seenCaseIds = {};



    // 1. Local in-memory ratings

    for (final r in _localRatings) {

      final cId = (r['case_id'] ?? '').toString();

      if (cId.isNotEmpty && !seenCaseIds.contains(cId)) {

        seenCaseIds.add(cId);

        final rVal = double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0;

        total += rVal;

        count++;

        reviews.add(Map<String, dynamic>.from(r));

      }

    }



    // 2. SharedPreferences persisted ratings

    try {

      final prefs = await SharedPreferences.getInstance();

      final existingJson = prefs.getString('local_case_ratings_list') ?? '[]';

      final list = (jsonDecode(existingJson) as List).cast<Map<String, dynamic>>();

      for (final r in list) {

        final cId = (r['case_id'] ?? '').toString();

        if (cId.isNotEmpty && !seenCaseIds.contains(cId)) {

          seenCaseIds.add(cId);

          final rVal = double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0;

          total += rVal;

          count++;

          reviews.add(Map<String, dynamic>.from(r));

        }

      }

    } catch (_) {}



    // 3. Remote MySQL database

    try {

      var query = supa.from('case_ratings').select().order('created_at', ascending: false);

      if (volunteerId.isNotEmpty) {

        query = query.eq('volunteer_id', volunteerId);

      }

      final res = await query;

      if (res is List) {

        for (final row in res) {

          final rowMap = Map<String, dynamic>.from(row);

          final cId = (rowMap['case_id'] ?? '').toString();

          if (cId.isNotEmpty && !seenCaseIds.contains(cId)) {

            seenCaseIds.add(cId);

            final rVal = double.tryParse(rowMap['rating']?.toString() ?? '5.0') ?? 5.0;

            rowMap['rating'] = rVal;

            total += rVal;

            count++;

            reviews.add(rowMap);

          }

        }

      }

    } catch (_) {}



    final avg = count > 0 ? (total / count) : 0.0;

    final resMap = {

      'avg_rating': avg,

      'total_reviews': count,

      'reviews': reviews,

    };

    _cachedRatingStats = resMap;

    return resMap;

  }



  static Map<String, dynamic> _cachedRatingStats = {'avg_rating': 0.0, 'total_reviews': 0, 'reviews': []};

  static Map<String, dynamic> get cachedRatingStats => _cachedRatingStats;



  static final Map<String, Stream<Map<String, dynamic>>> _memoizedRatingStats = {};



  static Stream<Map<String, dynamic>> ratingStatsStream([String volunteerId = '']) {

    if (_memoizedRatingStats.containsKey(volunteerId)) {

      return _memoizedRatingStats[volunteerId]!;

    }

    final s = _ratingStatsInternal(volunteerId).asBroadcastStream();

    _memoizedRatingStats[volunteerId] = s;

    return s;

  }



  static Stream<Map<String, dynamic>> _ratingStatsInternal([String volunteerId = '']) async* {

    yield await getVolunteerRatingStats(volunteerId);

    while (true) {

      await Future.delayed(const Duration(seconds: 4));

      yield await getVolunteerRatingStats(volunteerId);

    }

  }



  static Future<void> saveEmergencyContact(

      int priority, Map<String, dynamic> data) async {

    final userId = AuthService.currentUserId;

    final cleanPhone = (AuthService.demoSessionProfile?.phone ?? AuthService.user?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final contactEntry = {

      'id': 'contact_${DateTime.now().millisecondsSinceEpoch}',

      'beneficiary_id': userId,

      'priority': priority,

      ...data,

    };



    final nomPhone = (data['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

    final nomName = data['name']?.toString() ?? 'Nominee';

    final nomRel = data['relationship']?.toString() ?? 'Emergency Contact';

    if (nomPhone.isNotEmpty) {

      AuthService.registerLocalNominee(nomPhone, '123456', '$nomName ($nomRel)');

    }



    if (!_cachedEmergencyContacts.containsKey(userId)) {

      _cachedEmergencyContacts[userId] = [];

    }

    final idx = _cachedEmergencyContacts[userId]!

        .indexWhere((c) => c['priority'] == priority);

    if (idx >= 0) {

      _cachedEmergencyContacts[userId]![idx] = contactEntry;

    } else {

      _cachedEmergencyContacts[userId]!.add(contactEntry);

    }



    try {

      final prefs = await SharedPreferences.getInstance();

      await prefs.setString('saved_nominee_json_$userId', jsonEncode(contactEntry));

    } catch (_) {}



    try {

      await supa.from('emergency_contacts').upsert({

        'id': contactEntry['id'],

        'beneficiary_id': userId,

        'priority': priority,

        ...data,

      });

      if (nomPhone.isNotEmpty) {

        await supa.from('profiles').update({

          'nominee_name': nomName,

          'nominee_phone': nomPhone,

          'nominee_relation': nomRel,

        }).eq('id', userId);

        try {

          await supa.from('profiles').upsert({

            'id': 'nominee_$nomPhone',

            'phone': nomPhone,

            'full_name': '$nomName (Nominee)',

            'role': 'nominee',

            'password': '123456',

          });

        } catch (_) {}

      }

    } catch (_) {}

  }



  static Future<List<Map<String, dynamic>>> getEmergencyContacts([String? benId, bool requireSuccessfulFetch = false]) async {

    final userId = (benId != null && benId.isNotEmpty) ? benId : AuthService.currentUserId;

    if (userId.isEmpty) return [];



    // Purge stale local nominee key if belongs to staff number (e.g. 9003390440)

    try {

      final prefs = await SharedPreferences.getInstance();

      prefs.remove('saved_nominee_json_9003390440');

      prefs.remove('saved_nominee_json_user_1789984727');

    } catch (_) {}



    // 1. Check exact userId cache first

    if (_cachedEmergencyContacts.containsKey(userId) &&

        _cachedEmergencyContacts[userId]!.isNotEmpty) {

      return _cachedEmergencyContacts[userId]!;

    }



    // 2. Query database for this specific beneficiary_id

    try {

      final rows = await supa

          .from('emergency_contacts')

          .select()

          .eq('beneficiary_id', userId)

          .order('priority');

      if (rows is List && rows.isNotEmpty) {

        final list = List<Map<String, dynamic>>.from(rows);

        _cachedEmergencyContacts[userId] = list;

        return list;

      }

    } catch (_) {

      if (requireSuccessfulFetch) rethrow;

    }



    // 3. Check SharedPreferences STRICTLY for this specific beneficiary ID (never fallback to logged-in user or staff phone)

    try {

      final prefs = await SharedPreferences.getInstance();

      final savedStr = prefs.getString('saved_nominee_json_$userId');

      if (savedStr != null && savedStr.isNotEmpty) {

        final decoded = jsonDecode(savedStr) as Map<String, dynamic>;

        _cachedEmergencyContacts[userId] = [decoded];

        return [decoded];

      }

    } catch (_) {}



    return [];

  }

}



/// ─────────────────────── HOSPITALS ───────────────────────

class HospitalService {

  static final List<Hospital> _demoHospitals = [

    Hospital(

      id: 'hosp_sri_ramakrishna',

      name: 'Sri Ramakrishna Hospital',

      address: 'Avarampalayam Road, Siddhapudur, Coimbatore',

      area: 'Gandhipuram',

      phone: '0422-4500000',

      isActive: true,

    ),

    Hospital(

      id: 'hosp_psg',

      name: 'PSG Hospitals',

      address: 'Peelamedu, Avinashi Road, Coimbatore',

      area: 'Peelamedu',

      phone: '0422-2570170',

      isActive: true,

    ),

    Hospital(

      id: 'hosp_kmch',

      name: 'Kovai Medical Center & Hospital',

      address: 'Avinashi Road, Coimbatore',

      area: 'Avinashi Road',

      phone: '0422-4324324',

      isActive: true,

    ),

    Hospital(

      id: 'hosp_ganga',

      name: 'Ganga Hospital',

      address: 'Mettupalayam Road, Saibaba Colony, Coimbatore',

      area: 'Saibaba Colony',

      phone: '0422-2485000',

      isActive: true,

    ),

    Hospital(

      id: 'hosp_gknm',

      name: 'GKNM Hospital',

      address: 'Pappanaickenpalayam, Coimbatore',

      area: 'Pappanaickenpalayam',

      phone: '0422-2245000',

      isActive: true,

    ),

  ];



  static List<Hospital>? _cachedHospitalsList;

  static DateTime? _lastHospitalsFetch;



  static void invalidateCache() {

    _cachedHospitalsList = null;

    _lastHospitalsFetch = null;

  }



  static Future<List<Hospital>> fetchAllHospitals({bool activeOnly = false, bool forceRefresh = false}) async {

    if (!forceRefresh &&

        _cachedHospitalsList != null &&

        _lastHospitalsFetch != null &&

        DateTime.now().difference(_lastHospitalsFetch!).inSeconds < 30) {

      if (activeOnly) {

        return _cachedHospitalsList!.where((h) => h.isActive).toList();

      }

      return _cachedHospitalsList!;

    }



    List<Hospital> list = [];

    try {

      final rows = await supa.from('hospitals').select().order('name');

      if (rows is List && rows.isNotEmpty) {

        list = rows.map<Hospital>((j) => Hospital.fromJson(j)).toList();

      }

    } catch (_) {}



    if (list.isEmpty) {

      try {

        final res = await Api.get('/hospitals');

        if (res is List && res.isNotEmpty) {

          list = res.map<Hospital>((j) => Hospital.fromJson(Map<String, dynamic>.from(j))).toList();

        }

      } catch (_) {}

    }



    if (list.isEmpty) {

      list = [..._demoHospitals];

    }



    _cachedHospitalsList = list;

    _lastHospitalsFetch = DateTime.now();



    if (activeOnly) {

      return list.where((h) => h.isActive).toList();

    }

    return list;

  }



  static Future<void> addHospital({

    required String name,

    required String area,

    required String phone,

    String? address,

  }) async {

    final id = 'hosp_${DateTime.now().millisecondsSinceEpoch}';

    final h = Hospital(

      id: id,

      name: name,

      area: area,

      phone: phone,

      address: address,

      isActive: true,

    );



    if (_cachedHospitalsList != null) {

      _cachedHospitalsList!.add(h);

    }

    invalidateCache();



    try {

      await supa.from('hospitals').insert({

        'id': id,

        'name': name,

        'area': area,

        'phone': phone,

        'address': address,

        'is_active': true,

      });

    } catch (_) {}



    try {

      await Api.post('/hospitals', {

        'id': id,

        'name': name,

        'area': area,

        'phone': phone,

        'address': address,

        'is_active': 1,

      });

    } catch (_) {}

  }



  static Future<void> toggleHospitalStatus(String id, bool active) async {

    if (_cachedHospitalsList != null) {

      final idx = _cachedHospitalsList!.indexWhere((h) => h.id == id);

      if (idx >= 0) {

        final old = _cachedHospitalsList![idx];

        _cachedHospitalsList![idx] = Hospital(

          id: old.id,

          name: old.name,

          area: old.area,

          phone: old.phone,

          address: old.address,

          isActive: active,

        );

      }

    }

    invalidateCache();



    try {

      await supa.from('hospitals').update({'is_active': active}).eq('id', id);

    } catch (_) {}



    try {

      await Api.post('/hospitals', {

        'id': id,

        'is_active': active ? 1 : 0,

      });

    } catch (_) {}

  }



  static Future<void> updateHospital({

    required String id,

    required String name,

    required String area,

    required String phone,

    String? address,

    bool isActive = true,

  }) async {

    final updatedH = Hospital(

      id: id,

      name: name,

      area: area,

      phone: phone,

      address: address,

      isActive: isActive,

    );



    if (_cachedHospitalsList != null) {

      final idx = _cachedHospitalsList!.indexWhere((h) => h.id == id);

      if (idx >= 0) {

        _cachedHospitalsList![idx] = updatedH;

      } else {

        _cachedHospitalsList!.add(updatedH);

      }

    }

    invalidateCache();



    try {

      await supa.from('hospitals').upsert({

        'id': id,

        'name': name,

        'area': area,

        'phone': phone,

        'address': address,

        'is_active': isActive,

      });

    } catch (_) {}



    try {

      await Api.post('/hospitals', {

        'id': id,

        'name': name,

        'area': area,

        'phone': phone,

        'address': address,

        'is_active': isActive ? 1 : 0,

      });

    } catch (_) {}

  }



  static Future<void> deleteHospital(String id) async {

    if (_cachedHospitalsList != null) {

      _cachedHospitalsList!.removeWhere((h) => h.id == id);

    }

    invalidateCache();



    try {

      await supa.from('hospitals').delete().eq('id', id);

    } catch (_) {}



    try {

      await Api.delete('/hospitals?id=$id');

    } catch (_) {}

  }

}



/// ─────────────────────── STAFF SERVICE (FIELD EXECS & VOLUNTEERS) ───────────────────────

class StaffService {

  static Future<void> saveStaffLocally({

    required String id,

    required String name,

    required String phone,

    required String role,

    String? volunteerType,

    String? hospitalId,

    String? hospitalName,

    String? preferredArea,

  }) async {

    try {

      final prefs = await SharedPreferences.getInstance();

      final str = prefs.getString('saved_custom_staff_list_json');

      List<Map<String, dynamic>> list = [];

      if (str != null && str.isNotEmpty) {

        try {

          final decoded = jsonDecode(str) as List;

          list = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();

        } catch (_) {}

      }



      final area = (preferredArea != null && preferredArea.isNotEmpty)

          ? preferredArea

          : ((hospitalId != null || hospitalName != null) ? DataService.hospitalHubToCoverageArea(hospitalId, hospitalName) : null);



      final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');

      final idx = list.indexWhere((e) => (cleanPhone.isNotEmpty && e['phone'] == cleanPhone) || (id.isNotEmpty && e['id'] == id));

      final entry = {

        'id': id.isNotEmpty ? id : 'local_$cleanPhone',

        'name': name,

        'phone': cleanPhone,

        'role': role,

        'volunteer_type': volunteerType,

        'hospital_id': hospitalId,

        'hospital_name': hospitalName,

        'preferred_area': area,

        'coverage_area': area,

      };



      if (idx >= 0) {

        list[idx] = entry;

      } else {

        list.add(entry);

      }

      await prefs.setString('saved_custom_staff_list_json', jsonEncode(list));

    } catch (_) {}

  }



  static bool isDummyStaff({String? name, String? phone, String? id}) {

    final n = (name ?? '').toLowerCase();

    final p = (phone ?? '').replaceAll(RegExp(r'\D'), '');

    final i = (id ?? '').toLowerCase();

    return n.contains('hari') ||

        n.contains('ravi fe') ||

        n.contains('srinithi') ||

        n.contains('vwr volun') ||

        p == '9393939393' ||

        p == '8888888888' ||

        p == '6666666666' ||

        p == '9845945960' ||

        i == 'user_1788071742' ||

        i == 'user_1787908919' ||

        i == 'user_1788339816' ||

        i == 'user_1787910799';

  }



  static Future<List<Map<String, dynamic>>> loadLocalStaff() async {

    try {

      final prefs = await SharedPreferences.getInstance();

      final str = prefs.getString('saved_custom_staff_list_json');

      if (str != null && str.isNotEmpty) {

        final decoded = jsonDecode(str) as List;

        final list = decoded

            .map((e) => Map<String, dynamic>.from(e as Map))

            .where((e) => !isDummyStaff(

                  name: e['name']?.toString(),

                  phone: e['phone']?.toString(),

                  id: e['id']?.toString(),

                ))

            .toList();

        await prefs.setString('saved_custom_staff_list_json', jsonEncode(list));

        return list;

      }

    } catch (_) {}

    return [];

  }



  static Future<List<Map<String, dynamic>>> getAssignableStaff() async {

    final List<Map<String, dynamic>> result = [];

    final Set<String> seenIds = {};



    try {

      final profs = await supa.from('profiles').select().limit(50);

      if (profs is List) {

        for (final p in profs) {

          if (p is Map) {

            final role = (p['role'] ?? '').toString().toLowerCase();

            final vType = (p['volunteer_type'] ?? '').toString().toLowerCase();

            final name = (p['full_name'] ?? 'Staff Member').toString();

            final phone = (p['phone'] ?? '').toString();

            final id = (p['id'] ?? '').toString();



            if (isDummyStaff(name: name, phone: phone, id: id)) continue;

            if (role == 'secretary' || role == 'admin' || role == 'coordinator') continue;



            if (role == 'field_executive' ||

                role == 'volunteer' ||

                role.contains('exec') ||

                role.contains('volunteer')) {

              if (id.isNotEmpty && !seenIds.contains(id)) {

                seenIds.add(id);

                final isDual = role == 'field_executive_volunteer' ||

                    role == 'both' ||

                    vType == 'both';

                result.add({

                  'id': id,

                  'name': name,

                  'phone': phone,

                  'role': isDual

                      ? 'field_executive_volunteer'

                      : (role == 'volunteer' ? 'volunteer' : 'field_executive'),

                  'volunteer_type': vType,

                  'is_dual_role': isDual,

                  'hospital_id': p['hospital_id']?.toString(),

                  'hospital_name': p['hospital_name']?.toString(),

                });

              }

            }

          }

        }

      }

    } catch (_) {}



    try {

      final vols = await supa

          .from('volunteers')

          .select('id, hospital_id, volunteer_type, hospital_name');

      if (vols is List) {

        for (final v in vols) {

          if (v is Map) {

            final vId = v['id']?.toString() ?? '';

            final hId = v['hospital_id']?.toString();

            final hName = v['hospital_name']?.toString();

            final vType = v['volunteer_type']?.toString();

            final match = result.where((s) => s['id'] == vId || s['phone'] == vId);

            if (match.isNotEmpty) {

              if (hId != null && hId.isNotEmpty) match.first['hospital_id'] = hId;

              if (hName != null && hName.isNotEmpty) match.first['hospital_name'] = hName;

              if (vType != null && vType.isNotEmpty) match.first['volunteer_type'] = vType;

            }

          }

        }

      }

    } catch (_) {}



    try {

      final localStaff = await loadLocalStaff();

      for (final ls in localStaff) {

        final id = (ls['id'] ?? '').toString();

        final phone = (ls['phone'] ?? '').toString();

        final name = (ls['name'] ?? '').toString();

        final lsRole = (ls['role'] ?? '').toString().toLowerCase();

        if (isDummyStaff(name: name, phone: phone, id: id)) continue;

        if (lsRole == 'secretary' || lsRole == 'admin' || lsRole == 'coordinator') continue;



        final match = result.where((s) =>

            (id.isNotEmpty && s['id'] == id) ||

            (phone.isNotEmpty && s['phone'] == phone));

        if (match.isNotEmpty) {

          if (ls['hospital_id'] != null) match.first['hospital_id'] = ls['hospital_id'];

          if (ls['hospital_name'] != null) match.first['hospital_name'] = ls['hospital_name'];

          if (ls['role'] != null) match.first['role'] = ls['role'];

          if (ls['volunteer_type'] != null) match.first['volunteer_type'] = ls['volunteer_type'];

          if (ls['role'] == 'field_executive_volunteer' ||

              ls['role'] == 'both' ||

              ls['volunteer_type'] == 'both') {

            match.first['is_dual_role'] = true;

          }

        } else if ((id.isNotEmpty || phone.isNotEmpty) && (lsRole == 'field_executive' || lsRole == 'field_exec' || lsRole == 'volunteer' || lsRole == 'field_executive_volunteer' || lsRole == 'both')) {

          final isDual = ls['role'] == 'field_executive_volunteer' ||

              ls['role'] == 'both' ||

              ls['volunteer_type'] == 'both';

          result.add({

            'id': id.isNotEmpty ? id : 'local_$phone',

            'name': name.isNotEmpty ? name : 'Staff',

            'phone': phone,

            'role': isDual ? 'field_executive_volunteer' : (ls['role'] ?? 'field_executive'),

            'volunteer_type': ls['volunteer_type'],

            'is_dual_role': isDual,

            'hospital_id': ls['hospital_id'],

            'hospital_name': ls['hospital_name'],

          });

        }

      }

    } catch (_) {}



    return result;

  }

}





/// ─────────────────────── SOS / CASES ───────────────────────

class SosService {

  static final Map<String, String> _localStatusOverrides = {};

  static final List<SosCase> _localCases = [];



  static List<SosCase> _applyOverrides(List<SosCase> cases) {

    final list = cases.map((c) {

      if (_localStatusOverrides.containsKey(c.id)) {

        final dbStat = c.status.toLowerCase();

        final isDbTerminal = ['discharged', 'resolved', 'closed', 'cancelled', 'completed'].contains(dbStat);

        if (isDbTerminal || dbStat == _localStatusOverrides[c.id]?.toLowerCase()) {

          _localStatusOverrides.remove(c.id);

          return c;

        }

        return SosCase(

          id: c.id,

          caseNumber: c.caseNumber,

          beneficiaryId: c.beneficiaryId,

          assignedVolunteerId: c.assignedVolunteerId,

          hospitalId: c.hospitalId,

          status: _localStatusOverrides[c.id]!,

          triggeredAt: c.triggeredAt,

          notes: c.notes,

          raw: c.raw,

        );

      }

      return c;

    }).toList();



    list.sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

    return list;

  }



  static bool _isTriggering = false;

  static int _lastTriggerTime = 0;

  static Future<SosCase>? _inFlightTriggerFuture;

  static final Map<String, Future<SosCase>> _inFlightCreateCases = {};

  static final Map<String, int> _lastCreateCaseTimes = {};



  static Future<SosCase> triggerSos({

    double? lat,

    double? lng,

    String? hospitalId,

    String? notes,

  }) async {

    final nowMs = DateTime.now().millisecondsSinceEpoch;

    // If a request is already in-flight, await and return its result instead of triggering a duplicate

    if (_inFlightTriggerFuture != null) {

      return _inFlightTriggerFuture!;

    }

    // Prevent rapid multi-clicks within 3 seconds

    if ((nowMs - _lastTriggerTime < 3000) && _localCases.isNotEmpty) {

      return _localCases.first;

    }



    _inFlightTriggerFuture = _executeTriggerSos(

      lat: lat,

      lng: lng,

      hospitalId: hospitalId,

      notes: notes,

    );



    try {

      final result = await _inFlightTriggerFuture!;

      _lastTriggerTime = DateTime.now().millisecondsSinceEpoch;

      return result;

    } finally {

      _inFlightTriggerFuture = null;

    }

  }



  static Future<SosCase> _executeTriggerSos({

    double? lat,

    double? lng,

    String? hospitalId,

    String? notes,

  }) async {

    final activeCase = await getActiveCaseForCurrentBeneficiary();

    if (activeCase != null) {

      throw Exception('ACTIVE_CASE_EXISTS:${activeCase.displayCaseNumber}:${activeCase.status}:${activeCase.id}');

    }



    final u = AuthService.user;

    final demoProf = AuthService.demoSessionProfile;

    final benName =

        (AuthService.currentProfileSync?.fullName ?? demoProf?.fullName ?? u?.userMetadata?['full_name'] ?? 'Bharath')

            .toString();

    final benPhone = (AuthService.currentProfileSync?.phone ?? demoProf?.phone ?? u?.userMetadata?['phone'] ?? u?.phone ?? '9344538722')

        .toString()

        .replaceAll(RegExp(r'\D'), '');

    final benId = u?.id ?? (benPhone.isNotEmpty ? benPhone : 'ben_user');

    final benPhoto = demoProf?.photoUrl ?? '';

    String localPhoto = '';

    try {

      final prefs = await SharedPreferences.getInstance();

      localPhoto = (benPhone.isNotEmpty ? prefs.getString('saved_profile_photo_$benPhone') : null) ??

          prefs.getString('saved_profile_photo_url') ??

          prefs.getString('saved_profile_photo_current') ??

          '';

    } catch (_) {}

    final finalPhoto = benPhoto.isNotEmpty ? benPhoto : localPhoto;

    final taggedNotes = '${notes ?? ''}⟦BEN|$benName|$benPhone|$finalPhoto⟧';



    try {

      final row = await supa

          .from('sos_cases')

          .insert({

            'beneficiary_id': benId,

            'latitude': lat,

            'longitude': lng,

            'hospital_id': hospitalId,

            'notes': taggedNotes,

            'status': 'triggered',

          })

          .select()

          .single();

      final c = SosCase.fromJson(row);

      _localCases.insert(0, c);

      refreshLiveQueueNow();

      

      final sType = c.serviceType;

      final isEmg = c.isEmergency;

      final notifTitle = isEmg

          ? '🚨 Emergency Request'

          : (sType == 'OP Service'

              ? '🩺 OP Service Request'

              : (sType == 'IP Service'

                  ? '🏥 IP Admission Request'

                  : (sType == 'Tele Consultation'

                      ? '📞 Tele Consultation Request'

                      : '🤝 Care Service Request')));

      final notifBody = isEmg

          ? 'Emergency triggered for ${c.beneficiaryName} (${c.beneficiaryPhone}).'

          : '$sType requested for ${c.beneficiaryName} (${c.beneficiaryPhone}).';



      NotificationService.notifyCaseStakeholders(

        c: c,

        title: notifTitle,

        body: notifBody,

        isEmergency: isEmg,

      ).catchError((_) {});



      // Fire the first status update in the background so submit returns instantly

      addUpdate(c.id, 'triggered', note: notes ?? 'Request raised from app')

          .then((_) => refreshLiveQueueNow())

          .catchError((_) {});

      return c;

    } catch (e) {

      // 1. If connection interrupted, verify if the request succeeded on the server

      try {

        final recent = await supa

            .from('sos_cases')

            .eq('beneficiary_id', benId)

            .order('triggered_at', ascending: false)

            .limit(1);

        if (recent is List && recent.isNotEmpty) {

          final candidate = SosCase.fromJson(Map<String, dynamic>.from(recent.first));

          if (DateTime.now().difference(candidate.triggeredAt).inSeconds.abs() < 45) {

            _localCases.insert(0, candidate);

            refreshLiveQueueNow();

            return candidate;

          }

        }

      } catch (_) {}



      // 2. Never create phantom mock cases with fake IDs!

      rethrow;

    }

  }



  static Future<SosCase> createCaseForBeneficiary({

    required String beneficiaryId,

    required String beneficiaryName,

    required String beneficiaryPhone,

    String? beneficiaryPhoto,

    String? serviceType,

    String? hospitalId,

    String? notes,

    String? assignedVolunteerId,

    String? assignedExecName,

    double? lat,

    double? lng,

    DateTime? appointmentAt,

    String? createdById,

    String? createdByName,

    String? createdByPhone,

    String? createdByRole,

    bool? isCreatedByFieldExec,

  }) async {

    final dedupKey = '${beneficiaryId}_${serviceType ?? "Emergency"}_${hospitalId ?? ""}';

    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (_inFlightCreateCases.containsKey(dedupKey)) {

      return _inFlightCreateCases[dedupKey]!;

    }

    final lastTime = _lastCreateCaseTimes[dedupKey] ?? 0;

    if (nowMs - lastTime < 3000 && _localCases.isNotEmpty) {

      final existing = _localCases.where((c) => c.beneficiaryId == beneficiaryId).firstOrNull;

      if (existing != null) return existing;

    }



    final completer = Completer<SosCase>();

    _inFlightCreateCases[dedupKey] = completer.future;



    try {

      final c = await _executeCreateCaseForBeneficiary(

        beneficiaryId: beneficiaryId,

        beneficiaryName: beneficiaryName,

        beneficiaryPhone: beneficiaryPhone,

        beneficiaryPhoto: beneficiaryPhoto,

        serviceType: serviceType,

        hospitalId: hospitalId,

        notes: notes,

        assignedVolunteerId: assignedVolunteerId,

        assignedExecName: assignedExecName,

        lat: lat,

        lng: lng,

        appointmentAt: appointmentAt,

        createdById: createdById,

        createdByName: createdByName,

        createdByPhone: createdByPhone,

        createdByRole: createdByRole,

        isCreatedByFieldExec: isCreatedByFieldExec,

      );

      _lastCreateCaseTimes[dedupKey] = DateTime.now().millisecondsSinceEpoch;

      completer.complete(c);

      return c;

    } catch (e, st) {

      completer.completeError(e, st);

      rethrow;

    } finally {

      _inFlightCreateCases.remove(dedupKey);

    }

  }



  static Future<SosCase> _executeCreateCaseForBeneficiary({

    required String beneficiaryId,

    required String beneficiaryName,

    required String beneficiaryPhone,

    String? beneficiaryPhoto,

    String? serviceType,

    String? hospitalId,

    String? notes,

    String? assignedVolunteerId,

    String? assignedExecName,

    double? lat,

    double? lng,

    DateTime? appointmentAt,

    String? createdById,

    String? createdByName,

    String? createdByPhone,

    String? createdByRole,

    bool? isCreatedByFieldExec,

  }) async {

    // Active Case Verification: Block duplicate open requests for same beneficiary

    final cleanBenPhone = beneficiaryPhone.replaceAll(RegExp(r'\D'), '');

    final last10Ben = cleanBenPhone.length >= 10 ? cleanBenPhone.substring(cleanBenPhone.length - 10) : cleanBenPhone;



    final existingActive = cachedLiveQueue.where((c) {

      final s = c.status.toLowerCase();

      if (s == 'closed' || s == 'discharged' || s == 'resolved' || s == 'cancelled' || s == 'completed') return false;

      final cBenId = c.beneficiaryId.toLowerCase();

      final cPhone = c.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');

      final cLast10 = cPhone.length >= 10 ? cPhone.substring(cPhone.length - 10) : cPhone;

      return (beneficiaryId.isNotEmpty && (cBenId == beneficiaryId.toLowerCase() || cBenId == 'ben_$cleanBenPhone')) ||

             (last10Ben.isNotEmpty && (cPhone.contains(last10Ben) || cLast10 == last10Ben));

    }).firstOrNull;



    if (existingActive != null) {

      throw Exception('Beneficiary $beneficiaryName already has an active request (${existingActive.displayCaseNumber} · ${existingActive.status.toUpperCase()}). Please complete or close the existing request before creating a new one.');

    }



    final finalServiceType = serviceType ?? 'Emergency';

    final cleanProblem = (notes ?? '').trim();

    final problemPrefix = finalServiceType == 'OP Service'

        ? 'Problem: $cleanProblem'

        : (finalServiceType == 'IP Service'

            ? 'Admission Reason: $cleanProblem'

            : (finalServiceType == 'Tele Consultation'

                ? 'Doctor Consult: $cleanProblem'

                : (finalServiceType == 'Others'

                    ? 'Details: $cleanProblem'

                    : 'Emergency Problem: $cleanProblem')));



    final effectiveRole = (isCreatedByFieldExec == true) ? 'field_exec' : (createdByRole ?? '');

    final creatorTag = (createdByName != null && createdByName.isNotEmpty)
        ? ' ⟦CREATOR|${createdById ?? ''}|$createdByName|${createdByPhone ?? ''}|$effectiveRole⟧'
        : '';

    final taggedNotes = 'Service: $finalServiceType | $problemPrefix ⟦BEN|$beneficiaryName|$beneficiaryPhone|${beneficiaryPhoto ?? ''}⟧$creatorTag';

    final initialStatus = (assignedVolunteerId != null && assignedVolunteerId.isNotEmpty)

        ? 'volunteer_assigned'

        : 'triggered';



    String? finalAssignedStaffName = assignedExecName;

    String? finalAssignedStaffPhone;

    if (assignedVolunteerId != null && assignedVolunteerId.isNotEmpty) {

      try {

        final p = await AuthService.getProfileById(assignedVolunteerId);

        if (p != null) {

          finalAssignedStaffName ??= p.fullName;

          finalAssignedStaffPhone = p.phone;

        }

      } catch (_) {}

    }



    try {

      final row = await supa

          .from('sos_cases')

          .insert({

            'beneficiary_id': beneficiaryId,

            'latitude': lat,

            'longitude': lng,

            'hospital_id': (hospitalId != null && hospitalId.isNotEmpty) ? hospitalId : null,

            'assigned_volunteer_id': (assignedVolunteerId != null && assignedVolunteerId.isNotEmpty) ? assignedVolunteerId : null,

            'assigned_staff_name': finalAssignedStaffName,

            'assigned_staff_phone': finalAssignedStaffPhone,

            'notes': taggedNotes,

            'status': initialStatus,

            if (appointmentAt != null) 'appointment_at': appointmentAt.toUtc().toIso8601String(),

          })

          .select()

          .single();

      final rowMap = Map<String, dynamic>.from(row);

      if (appointmentAt != null && (rowMap['appointment_at'] == null || rowMap['appointment_at'].toString().isEmpty)) {

        rowMap['appointment_at'] = appointmentAt.toUtc().toIso8601String();

      }

      if (createdByName != null && createdByName.isNotEmpty) {
        rowMap['created_by_name'] = createdByName;
        rowMap['created_by_phone'] = createdByPhone;
        rowMap['created_by_role'] = effectiveRole;
        rowMap['is_created_by_field_exec'] = isCreatedByFieldExec == true || effectiveRole.contains('field');
      }

      final c = SosCase.fromJson(rowMap);

      _localCases.insert(0, c);

      refreshLiveQueueNow();

      

      final phoneStr = (finalAssignedStaffPhone != null && finalAssignedStaffPhone.isNotEmpty) ? ' (Ph: $finalAssignedStaffPhone)' : '';

      final updateNote = (finalAssignedStaffName != null && finalAssignedStaffName.isNotEmpty)

          ? 'Assigned to $finalAssignedStaffName$phoneStr'

          : 'Request created for beneficiary';



      NotificationService.notifyCaseStakeholders(

        c: c,

        title: c.isEmergency ? '🚨 Emergency Request' : '📋 New ${c.serviceType} Request',

        body: 'Request ${c.displayCaseNumber} created for $beneficiaryName ($beneficiaryPhone).',

        isEmergency: c.isEmergency,

      ).catchError((_) {});



      if (assignedVolunteerId != null && assignedVolunteerId.isNotEmpty) {

        final volAlertTitle = '📋 New Request Assigned · ${c.displayCaseNumber}';

        final volAlertBody = 'You have been assigned to assist $beneficiaryName at ${c.hospitalName ?? "Hospital"}. Tap to open case details.';

        NotificationService.sendNotification(userId: assignedVolunteerId, title: volAlertTitle, body: volAlertBody, caseId: c.id).catchError((_) {});

        if (finalAssignedStaffPhone != null && finalAssignedStaffPhone.isNotEmpty) {

          NotificationService.sendNotification(userId: finalAssignedStaffPhone, title: volAlertTitle, body: volAlertBody, caseId: c.id).catchError((_) {});

          NotificationService.sendNotification(userId: 'user_$finalAssignedStaffPhone', title: volAlertTitle, body: volAlertBody, caseId: c.id).catchError((_) {});

        }

      }



      addUpdate(c.id, initialStatus, note: updateNote)

          .then((_) => refreshLiveQueueNow())

          .catchError((_) {});

      return c;

    } catch (e) {

      // 1. If connection interrupted, verify if the request succeeded on the server

      try {

        final recent = await supa

            .from('sos_cases')

            .eq('beneficiary_id', beneficiaryId)

            .order('triggered_at', ascending: false)

            .limit(1)

            .timeout(const Duration(seconds: 3));

        if (recent is List && recent.isNotEmpty) {

          final candidate = SosCase.fromJson(Map<String, dynamic>.from(recent.first));

          if (DateTime.now().difference(candidate.triggeredAt).inSeconds.abs() < 45) {

            _localCases.insert(0, candidate);

            refreshLiveQueueNow();

            return candidate;

          }

        }

      } catch (_) {}



      // 2. Never create phantom mock cases with fake IDs!

      rethrow;

    }

  }



  static Future<void> cancelCaseAsDropOut(String caseId, {String? reason}) async {

    final cleanReason = (reason != null && reason.trim().isNotEmpty) ? reason.trim() : 'Beneficiary Dropped Out of Request';

    final dropOutNote = '[DROPOUT] Beneficiary Dropped Out: $cleanReason';

    _localStatusOverrides[caseId] = 'cancelled';

    await addUpdate(caseId, 'cancelled', note: dropOutNote);

    try {

      await supa.from('sos_cases').update({

        'status': 'cancelled',

        'notes': dropOutNote,

        'cancel_reason': cleanReason,

        'cancelled_by': 'Beneficiary Drop Out',

      }).eq('id', caseId);

    } catch (_) {}

    refreshLiveQueueNow();

  }



  static Future<void> cancelRequest(String caseId, {required String reason, String? cancelledBy}) async {

    final cleanReason = reason.trim().isNotEmpty ? reason.trim() : 'Requested cancellation';

    final byStr = (cancelledBy != null && cancelledBy.isNotEmpty) ? ' by $cancelledBy' : '';

    final cancelNote = 'Request Cancelled$byStr: $cleanReason';

    _localStatusOverrides[caseId] = 'cancelled';

    await addUpdate(caseId, 'cancelled', note: cancelNote);

    try {

      await supa.from('sos_cases').update({

        'status': 'cancelled',

        'notes': cancelNote,

        'cancel_reason': cleanReason,

        'cancelled_by': cancelledBy ?? 'User',

      }).eq('id', caseId);

    } catch (_) {}

    refreshLiveQueueNow();

  }



  static Future<SosCase> editRequest({

    required String caseId,

    required String hospitalId,

    required String hospitalName,

    required String serviceType,

    required String problemNotes,

    String? assignedVolunteerId,

    bool updateAssignment = false,

    String? editedBy,

  }) async {

    final cleanProblem = problemNotes.trim();



    // Load persisted values before editing; never guess the current assignment.

    final currentRow = await CaseEditStore.read(caseId);
    final oldNotes = currentRow['notes']?.toString() ?? '';
    final metadataStart = oldNotes.indexOf('⟦BEN|');
    final metadata = metadataStart < 0 ? '' : oldNotes.substring(metadataStart);

    String currentStatus = currentRow['status']?.toString() ?? 'triggered';
    final oldAssignedVolId = currentRow['assigned_volunteer_id']?.toString();

    // 2. Resolve Old and New Assigned Volunteer
    String? finalAssignedVolId = oldAssignedVolId;
    String? oldStaffName;
    String? oldStaffPhone;
    String? newStaffName;
    String? newStaffPhone;

    if (oldAssignedVolId != null && oldAssignedVolId.isNotEmpty && oldAssignedVolId != 'none') {
      try {
        final p = await AuthService.getProfileById(oldAssignedVolId);
        oldStaffName = p?.fullName;
        oldStaffPhone = p?.phone;
      } catch (_) {}
      oldStaffName ??= 'Field Executive';
    }

    if (updateAssignment) {
      if (assignedVolunteerId == null || assignedVolunteerId.isEmpty || assignedVolunteerId == 'none') {
        finalAssignedVolId = null;
        currentStatus = 'triggered';
      } else {
        finalAssignedVolId = assignedVolunteerId;
        if (finalAssignedVolId != oldAssignedVolId) currentStatus = 'volunteer_assigned';
        try {
          final p = await AuthService.getProfileById(assignedVolunteerId);
          newStaffName = p?.fullName;
          newStaffPhone = p?.phone;
        } catch (_) {}
        newStaffName ??= 'Field Executive';
      }
    } else if (finalAssignedVolId != null && finalAssignedVolId.isNotEmpty && finalAssignedVolId != 'none') {
      newStaffName = oldStaffName;
      newStaffPhone = oldStaffPhone;
    }

    final staffTag = (finalAssignedVolId != null && finalAssignedVolId.isNotEmpty && newStaffName != null)
        ? ' · Assigned to $newStaffName${(newStaffPhone != null && newStaffPhone.isNotEmpty) ? " (Ph: $newStaffPhone)" : ""}'
        : '';
    final newNotes = 'Service: $serviceType | Hospital: $hospitalName$staffTag | Problem: $cleanProblem${metadata.isEmpty ? '' : ' $metadata'}';

    // 3. Update sos_cases table with new hospital, service type, notes, and assignment
    final updateData = <String, dynamic>{
      'hospital_id': hospitalId,
      'service_type': serviceType,
      'notes': newNotes,
      'status': currentStatus,
    };
    if (updateAssignment) {
      updateData['assigned_volunteer_id'] = finalAssignedVolId;
    }

    // Only publish local state and timeline updates after persistence is confirmed.
    final savedRow = await CaseEditStore.save(caseId, updateData);
    if (finalAssignedVolId != null && finalAssignedVolId.isNotEmpty) {
      savedRow['assigned_staff_name'] = newStaffName;
      savedRow['assigned_staff_phone'] = newStaffPhone;
      savedRow['assigned_volunteer_id'] = finalAssignedVolId;
    } else if (updateAssignment) {
      savedRow['assigned_staff_name'] = null;
      savedRow['assigned_staff_phone'] = null;
      savedRow['assigned_volunteer_id'] = null;
    }
    savedRow['hospital_name'] = hospitalName;
    savedRow['service_type'] = serviceType;

    final savedCase = SosCase.fromJson(savedRow);
    publishSavedCase(savedCase);

    // 6. Handle Notifications and Timeline Note
    final byStr = (editedBy != null && editedBy.isNotEmpty) ? ' by $editedBy' : '';
    String timelineNote = 'Request Details Updated$byStr: Hospital changed to $hospitalName ($serviceType) · Notes: $cleanProblem';



    if (updateAssignment && oldAssignedVolId != finalAssignedVolId) {

      if (finalAssignedVolId != null && finalAssignedVolId.isNotEmpty) {

        final newPhoneStr = (newStaffPhone != null && newStaffPhone.isNotEmpty) ? ' (Ph: $newStaffPhone)' : '';

        if (oldAssignedVolId != null && oldAssignedVolId.isNotEmpty) {

          final oldPhoneStr = (oldStaffPhone != null && oldStaffPhone.isNotEmpty) ? ' (Ph: $oldStaffPhone)' : '';

          timelineNote = 'Assignment transferred to $newStaffName$newPhoneStr. Old assignment for $oldStaffName$oldPhoneStr cancelled due to hospital change to $hospitalName';

        } else {

          timelineNote = 'Assigned to $newStaffName$newPhoneStr · Hospital: $hospitalName';

        }

      } else if (oldAssignedVolId != null && oldAssignedVolId.isNotEmpty) {

        final oldPhoneStr = (oldStaffPhone != null && oldStaffPhone.isNotEmpty) ? ' (Ph: $oldStaffPhone)' : '';

        timelineNote = 'Assignment for $oldStaffName$oldPhoneStr cancelled due to hospital change to $hospitalName';

      }



      if (oldAssignedVolId != null && oldAssignedVolId.isNotEmpty) {

        try {

          final cObj = _localCases.firstWhere((c) => c.id == caseId, orElse: () => _cachedCases.first);

          NotificationService.notifyCaseStakeholders(

            c: cObj,

            title: '⚠️ Assignment Cancelled',

            body: 'Request ${cObj.displayCaseNumber} assignment was cancelled due to hospital change to $hospitalName.',

          ).catchError((_) {});

        } catch (_) {}

      }



      if (finalAssignedVolId != null && finalAssignedVolId.isNotEmpty) {

        try {

          final cObj = _localCases.firstWhere((c) => c.id == caseId, orElse: () => _cachedCases.first);

          final alertTitle = '📋 Request Assigned · ${cObj.displayCaseNumber}';

          final alertBody = 'You have been assigned to assist ${cObj.beneficiaryName} at $hospitalName. Tap to open case details.';

          NotificationService.sendNotification(userId: finalAssignedVolId, title: alertTitle, body: alertBody, caseId: caseId).catchError((_) {});

          if (newStaffPhone != null && newStaffPhone.isNotEmpty) {

            NotificationService.sendNotification(userId: newStaffPhone, title: alertTitle, body: alertBody, caseId: caseId).catchError((_) {});

            NotificationService.sendNotification(userId: 'user_$newStaffPhone', title: alertTitle, body: alertBody, caseId: caseId).catchError((_) {});

          }

          NotificationService.notifyCaseStakeholders(

            c: cObj,

            title: '👮 Request Assigned',

            body: 'Request ${cObj.displayCaseNumber} at $hospitalName has been assigned to you.',

          ).catchError((_) {});

        } catch (_) {}

      }

    }



    await addUpdate(

      caseId,

      currentStatus,

      note: timelineNote,

      updateCaseStatus: false,

    );

    refreshLiveQueueNow();

    return savedCase;

  }



  /// History can trigger a fresh read, but cannot overwrite the current case.

  static void noteLiveStatus(String caseId, String status) {

    final s = status.trim().toLowerCase();

    if (s.isEmpty) return;

    refreshLiveQueueNow();

  }



  static Future<void> addUpdate(String caseId, String status,

      {String? note, bool updateCaseStatus = true}) async {

    const terminalStatuses = {'discharged', 'completed', 'closed', 'cancelled', 'resolved'};

    final existingCase = await getCaseById(caseId);

    final currentStatus = (_localStatusOverrides[caseId] ?? existingCase?.status ?? '').toLowerCase().trim();

    final incomingStatus = status.toLowerCase().trim();

    if (incomingStatus == 'reopened') {

      _localStatusOverrides.remove(caseId);

    } else if (terminalStatuses.contains(currentStatus) && !terminalStatuses.contains(incomingStatus)) {

      debugPrint('[SosService] Ignored status update ($status) for already terminal case $caseId ($currentStatus)');

      return;

    }



    final cleanNote = note?.trim();



    if (updateCaseStatus) {

      final saved = await CaseEditStore.save(caseId, {'status': status});

      publishSavedCase(SosCase.fromJson(saved));

    }



    try {

      final existing = await supa

          .from('case_updates')

          .select('status, note')

          .eq('case_id', caseId)

          .order('created_at', ascending: false)

          .limit(1);

      if (existing.isNotEmpty && existing.first['status'] == status) {

        final existingNote = (existing.first['note'] ?? '').toString().trim().toLowerCase();

        final newNote = (cleanNote ?? '').toLowerCase();

        // Skip duplicate update if note is empty, identical, or both are generic acceptance messages

        if (cleanNote == null || cleanNote.isEmpty || existingNote == newNote ||

            (status == 'ambulance_dispatched' && (existingNote.contains('accept') || newNote.contains('accept')))) {

          refreshLiveQueueNow();

          return;

        }

      }

    } catch (_) {}



    try {

      await supa.from('case_updates').insert({

        'case_id': caseId,

        'status': status,

        'note': (cleanNote != null && cleanNote.isNotEmpty) ? cleanNote : null,

        'updated_by': AuthService.user?.id,

      });

    } catch (_) {}



    final matched = _cachedCases.where((c) => c.id == caseId);

    if (matched.isNotEmpty && currentStatus != incomingStatus) {

      final c = matched.first;

      final statLabel = caseStatusLabels[status] ?? status;

      NotificationService.notifyCaseStakeholders(

        c: c,

        title: '🔄 Request ${c.displayCaseNumber} Update',

        body: '$statLabel · ${c.beneficiaryName}${note != null ? " ($note)" : ""}',

        isEmergency: status == 'triggered',

      ).catchError((_) {});

    }



    refreshLiveQueueNow();

  }



  static Future<SosCase> updateCaseAppointment(String caseId, DateTime? appointmentAt) async {

    if (appointmentAt != null && !appointmentAt.isAfter(DateTime.now())) {

      throw ArgumentError('Choose a future appointment date and time.');

    }

    final savedRow = await CaseEditStore.save(caseId, {

      'appointment_at': appointmentAt?.toUtc().toIso8601String(),

    });

    final savedCase = SosCase.fromJson(savedRow);

    publishSavedCase(savedCase);

    await refreshLiveQueueNow();

    return savedCase;

  }



  static Future<SosCase> assignVolunteer(

      String caseId, String volunteerId, String hospitalId, {String? execName, String? execPhone,

      DateTime? appointmentAt, bool updateAppointment = false}) async {

    final execProf = await AuthService.getProfileById(volunteerId);

    final staffId = execProf?.id ?? volunteerId;

    final realExecName = (execProf?.fullName != null && execProf!.fullName.isNotEmpty)

        ? execProf.fullName

        : (execName != null && execName.isNotEmpty ? execName : 'Field Executive');

    final realExecPhone = (execProf?.phone != null && execProf!.phone!.isNotEmpty)

        ? execProf.phone!

        : (execPhone ?? '');



    final noteText = realExecPhone.isNotEmpty

        ? 'Assigned to $realExecName (Ph: $realExecPhone)'

        : 'Assigned to $realExecName';



    // Update case notes with staff assignment

    final currentCase = SosCase.fromJson(await CaseEditStore.read(caseId));

    String updatedNotes = currentCase.notes ?? '';

    if (updatedNotes.contains('Assigned to')) {

      updatedNotes = updatedNotes.replaceAll(RegExp(r' · Assigned to [^⟦\n]+'), '');

      updatedNotes = updatedNotes.replaceAll(RegExp(r'Assigned to [^⟦\n|]+[|·]?'), '');

    }

    if (updatedNotes.contains('⟦BEN|')) {

      final parts = updatedNotes.split('⟦BEN|');

      updatedNotes = '${parts[0].trim()} · $noteText ⟦BEN|${parts[1]}';

    } else {

      updatedNotes = updatedNotes.isNotEmpty ? '$updatedNotes · $noteText' : noteText;

    }



    // Persist the assignment and status together before showing success anywhere.

    final savedRow = await CaseEditStore.save(caseId, {

      'assigned_volunteer_id': staffId,

      'status': 'volunteer_assigned',

      'notes': updatedNotes,

      if (updateAppointment) 'appointment_at': appointmentAt?.toUtc().toIso8601String(),

      if (hospitalId.isNotEmpty) 'hospital_id': hospitalId,

    });

    savedRow['assigned_staff_name'] = realExecName;

    savedRow['assigned_staff_phone'] = realExecPhone;

    final savedCase = SosCase.fromJson(savedRow);

    publishSavedCase(savedCase);

    await addUpdate(caseId, 'volunteer_assigned', note: noteText, updateCaseStatus: false);



    final requestNumber = savedCase.displayCaseNumber;

    final hospitalName = savedCase.hospitalName ?? 'Hospital';

    final alertTitle = '📋 New Request Assigned · $requestNumber';

    final alertBody = 'You have been assigned to assist ${savedCase.beneficiaryName} at $hospitalName. Tap to open case details.';

    NotificationService.sendNotification(userId: staffId, title: alertTitle, body: alertBody, caseId: caseId).catchError((_) {});

    if (realExecPhone.isNotEmpty) {

      NotificationService.sendNotification(userId: realExecPhone, title: alertTitle, body: alertBody, caseId: caseId).catchError((_) {});

      NotificationService.sendNotification(userId: 'user_$realExecPhone', title: alertTitle, body: alertBody, caseId: caseId).catchError((_) {});

    }

    NotificationService.notifyCaseStakeholders(

      c: savedCase,

      title: '👮 Field Executive Assigned',

      body: '$realExecName${realExecPhone.isNotEmpty ? " ($realExecPhone)" : ""} has been assigned to request $requestNumber. You can call them directly in the app.',

    ).catchError((_) {});

    refreshLiveQueueNow();

    return savedCase;

  }



  /// Self-assign and start working on a request directly (before Coordinator allocation)

  static Future<SosCase> selfAssignAndAcceptCase({

    required String caseId,

    required Profile profile,

    String? note,

  }) async {

    final staffId = profile.id;

    final staffName = profile.fullName;

    final staffPhone = (profile.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final staffPhoto = profile.photoUrl ?? '';

    final isFE = profile.role == 'field_executive' || profile.volunteerType == 'salaried' || staffName.toLowerCase().contains('field exec');

    final roleLabel = isFE ? 'Field Executive' : 'Volunteer';



    final existingCase = await getCaseById(caseId);

    String updatedNotes = existingCase?.notes ?? '';

    final staffTag = '⟦STAFF|$staffName|$staffPhone|${isFE ? "field_executive" : "volunteer"}|$staffPhoto⟧';

    if (!updatedNotes.contains('⟦STAFF|')) {

      updatedNotes = '$updatedNotes $staffTag'.trim();

    }



    try {

      await supa.from('sos_cases').update({

        'assigned_volunteer_id': staffId,

        'assigned_staff_name': staffName,

        'assigned_staff_phone': staffPhone,

        'assigned_staff_role': isFE ? 'field_executive' : 'volunteer',

        'assigned_staff_photo_url': staffPhoto.isNotEmpty ? staffPhoto : null,

        'status': 'volunteer_assigned',

        'notes': updatedNotes,

      }).eq('id', caseId);

    } catch (_) {}



    final logNote = note ?? '$roleLabel $staffName accepted and started working on this request.';

    await addUpdate(caseId, 'volunteer_assigned', note: logNote);



    _localStatusOverrides[caseId] = 'volunteer_assigned';

    final updatedCase = (existingCase ?? SosCase(

      id: caseId,

      beneficiaryId: '',

      status: 'volunteer_assigned',

      triggeredAt: DateTime.now(),

    )).copyWith(

      assignedVolunteerId: staffId,

      status: 'volunteer_assigned',

      notes: updatedNotes,

      raw: {

        if (existingCase != null) ...existingCase.raw,

        'assigned_volunteer_id': staffId,

        'assigned_staff_name': staffName,

        'assigned_staff_phone': staffPhone,

        'assigned_staff_role': isFE ? 'field_executive' : 'volunteer',

        'assigned_staff_photo_url': staffPhoto,

        'status': 'volunteer_assigned',

        'notes': updatedNotes,

      },

    );



    // Update in local cache

    final idx = _cachedCases.indexWhere((c) => c.id == caseId);

    if (idx != -1) {

      _cachedCases[idx] = updatedCase;

    } else {

      _cachedCases.insert(0, updatedCase);

    }



    // Notify Coordinators & Beneficiary that staff took up the case directly

    NotificationService.notifyCaseStakeholders(

      c: updatedCase,

      title: '👮 $roleLabel Self-Assigned: ${updatedCase.displayCaseNumber}',

      body: '$staffName${staffPhone.isNotEmpty ? " ($staffPhone)" : ""} has accepted and started working on ${updatedCase.serviceType} for ${updatedCase.beneficiaryName}.',

    ).catchError((_) {});



    SoundService.playUpdateChime();

    refreshLiveQueueNow();

    return updatedCase;

  }



  static Future<SosCase?> getActiveCaseForCurrentBeneficiary() async {

    final u = AuthService.user;

    final prof = AuthService.demoSessionProfile;

    final userPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final userId = u?.id ?? prof?.id ?? '';

    final userFullName = (prof?.fullName ?? u?.userMetadata?['full_name'] ?? '').trim().toLowerCase();



    bool checkIsMine(SosCase c) {

      final cBen = c.beneficiaryId.trim();

      final cBenPhone = cBen.replaceAll(RegExp(r'\D'), '');

      final cNotes = (c.notes ?? '').toLowerCase();

      final cPatient = c.patientName.toLowerCase();

      final cBenName = c.beneficiaryName.toLowerCase();



      if (userId.isNotEmpty && (cBen == userId || cBen.contains(userId))) return true;

      if (userPhone.isNotEmpty && (cBenPhone == userPhone || cNotes.contains(userPhone))) return true;

      if (userFullName.isNotEmpty && (cPatient.contains(userFullName) || cBenName.contains(userFullName) || cNotes.contains(userFullName))) return true;

      return false;

    }



    bool checkIsActive(SosCase c) {

      final effectiveStatus = (_localStatusOverrides[c.id] ?? c.status).toLowerCase().trim();

      return !['discharged', 'closed', 'resolved', 'cancelled', 'completed'].contains(effectiveStatus);

    }



    // 1. ALWAYS query the live authoritative database FIRST

    try {

      final rows = await supa

          .from('sos_cases')

          .select()

          .order('triggered_at', ascending: false)

          .limit(50);

      if (rows is List) {

        // Sync real cases into local state

        for (final r in rows) {

          final c = SosCase.fromJson(r);

          final existingIdx = _localCases.indexWhere((x) => x.id == c.id);

          if (existingIdx >= 0) {

            _localCases[existingIdx] = c;

          }

          final stat = c.status.toLowerCase().trim();

          if (['discharged', 'closed', 'resolved', 'cancelled', 'completed'].contains(stat)) {

            _localStatusOverrides.remove(c.id);

          }

        }



        for (final r in rows) {

          final c = SosCase.fromJson(r);

          if (checkIsMine(c) && checkIsActive(c)) {

            final stat = (_localStatusOverrides[c.id] ?? c.status).toLowerCase();

            return c.copyWith(status: stat);

          }

        }



        // Server confirmed no active case for this user.

        // Prune any stale in-memory mock cases so the user is never blocked!

        _localCases.removeWhere((c) => checkIsMine(c) && (c.id.startsWith('case_') || (c.caseNumber ?? '').startsWith('REQ-2026-00')));

        return null;

      }

    } catch (_) {}



    // 2. Fallback to cachedLiveQueue only if network failed

    for (final c in cachedLiveQueue) {

      if (checkIsMine(c) && checkIsActive(c)) {

        final stat = (_localStatusOverrides[c.id] ?? c.status).toLowerCase();

        return c.copyWith(status: stat);

      }

    }



    // 3. Fallback to local in-memory cases only if network failed

    for (final c in _localCases) {

      if (checkIsMine(c) && checkIsActive(c)) {

        final stat = (_localStatusOverrides[c.id] ?? c.status).toLowerCase();

        return c.copyWith(status: stat);

      }

    }



    return null;

  }



  // Signature of the status-relevant fields — used to suppress stream events

  // that don't actually change anything (so screens update ONLY on real change).

  static String _casesSig(List<SosCase> list) =>

      list.map((c) => '${c.id}:${c.status}:${c.assignedVolunteerId ?? ''}').join('|');



  // Memoized so repeated inline `stream: SosService.myCasesStream()` calls in

  // build() return the SAME stream instance — otherwise a new stream each build

  static List<SosCase> getMyCases() {

    final u = AuthService.user;

    final prof = AuthService.demoSessionProfile;

    final userPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final userId = u?.id ?? prof?.id ?? '';

    final fullName = prof?.fullName ?? '';



    return cachedLiveQueue.where((c) {

      final cBenId = c.beneficiaryId.replaceAll(RegExp(r'\D'), '');

      final cNotes = c.notes ?? '';

      return (userId.isNotEmpty && c.beneficiaryId == userId) ||

          (userPhone.isNotEmpty && (cBenId == userPhone || cNotes.contains(userPhone))) ||

          (fullName.isNotEmpty && cNotes.contains(fullName));

    }).toList();

  }



  // makes StreamBuilder re-subscribe every frame, which blinks the screen.

  static Stream<List<SosCase>>? _myCasesMemo;

  static String? _myCasesKey;

  static Stream<List<SosCase>> myCasesStream() {

    final u = AuthService.user;

    final prof = AuthService.demoSessionProfile;

    final userPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final userId = u?.id ?? prof?.id ?? '';

    final fullName = prof?.fullName ?? '';

    final key = '$userId|$userPhone|$fullName';

    if (_myCasesMemo != null && _myCasesKey == key) return _myCasesMemo!;

    _myCasesKey = key;

    // Derive from the app-lifetime liveQueue broadcast (one poll for everyone).

    _myCasesMemo = liveQueueStream()

        .map((all) {

          return all.where((c) {

            final cBenId = c.beneficiaryId.replaceAll(RegExp(r'\D'), '');

            final cNotes = c.notes ?? '';

            return (userId.isNotEmpty && c.beneficiaryId == userId) ||

                (userPhone.isNotEmpty && (cBenId == userPhone || cNotes.contains(userPhone))) ||

                (fullName.isNotEmpty && cNotes.contains(fullName));

          }).toList();

        })

        // Emit only when MY cases' status/assignment actually changed.

        .distinct((a, b) => _casesSig(a) == _casesSig(b))

        .asBroadcastStream();

    return _myCasesMemo!;

  }



  static final List<SosCase> _demoSosCases = [];

  static bool _wipedData = false;



  static void clearRequests() {

    _localCases.clear();

    _demoSosCases.clear();

    _localStatusOverrides.clear();

    _cachedCases.clear();

    _lastPublishedQueue = null;

    if (_liveQueueCtrl != null && !_liveQueueCtrl!.isClosed) {

      _liveQueueCtrl!.add([]);

    }

  }



  static Future<void> clearAllCases() async {

    clearRequests();

    try {

      await supa.from('case_updates').delete().neq('id', '00000000-0000-0000-0000-000000000000');

    } catch (_) {}

    try {

      await supa.from('sos_cases').delete().neq('id', '00000000-0000-0000-0000-000000000000');

    } catch (_) {}

  }



  static Future<void> wipeAllData() async {

    _wipedData = true;

    clearRequests();

    DataService._cachedEmergencyContacts.clear();

    DataService._globalUserPhotos.clear();

    AuthService._registeredLocalAccounts.clear();

    AuthService._demoSessionProfile = null;

    try {

      final prefs = await SharedPreferences.getInstance();

      await prefs.clear();

    } catch (_) {}

    await clearAllCases();

  }



  static StreamController<List<SosCase>>? _liveQueueCtrl;

  static Timer? _liveQueuePollTimer;

  static List<SosCase> _cachedCases = [];

  static String? _lastPublishedQueue;



  static void publishSavedCase(SosCase saved) {

    _queueRevision++;

    _localStatusOverrides.remove(saved.id);

    for (var i = 0; i < _localCases.length; i++) {

      if (_localCases[i].id == saved.id) _localCases[i] = saved;

    }

    final index = _cachedCases.indexWhere((c) => c.id == saved.id);

    if (index < 0) {

      _cachedCases.add(saved);

    } else {

      _cachedCases[index] = saved;

    }

    _lastPublishedQueue = null;

    _publishLiveQueue(_cachedCases);

  }



  static void _publishLiveQueue(List<SosCase> cases) {

    final snapshot = jsonEncode(cases.map((c) => {

      ...c.raw,

      'id': c.id,

      'status': c.status,

      'assigned_volunteer_id': c.assignedVolunteerId,

      'hospital_id': c.hospitalId,

      'notes': c.notes,

    }).toList());

    if (_liveQueueCtrl != null && !_liveQueueCtrl!.isClosed &&

        snapshot != _lastPublishedQueue) {

      _lastPublishedQueue = snapshot;

      _liveQueueCtrl!.add(List<SosCase>.unmodifiable(cases));

    }

  }

  static Future<void>? _queueRefreshInFlight;

  static bool _queueRefreshRequested = false;

  static int _queueRevision = 0;

  static bool _hasFetchedLiveQueueOnce = false;

  static bool get hasFetchedLiveQueueOnce => _hasFetchedLiveQueueOnce;

  // null = first load, false = failed first load, true = usable server data.

  static final liveQueueReady = ValueNotifier<bool?>(null);



  static final Map<String, String> _lastObservedCaseStatuses = {};

  static final Map<String, String?> _lastObservedAssignedVolIds = {};

  static final Set<String> _knownObservedCaseIds = {};

  static StreamController<RealtimeAlertEvent>? _realtimeAlertCtrl;



  static Stream<RealtimeAlertEvent> get realtimeAlertStream {

    _realtimeAlertCtrl ??= StreamController<RealtimeAlertEvent>.broadcast();

    return _realtimeAlertCtrl!.stream;

  }



  static void emitAlert(RealtimeAlertEvent event) {

    if (event.type == 'emergency' || event.type == 'new_request') {

      SoundService.playAlert();

    } else {

      SoundService.playUpdateChime();

    }

    SoundService.showBrowserNotification(event.title, event.body);

    _realtimeAlertCtrl ??= StreamController<RealtimeAlertEvent>.broadcast();

    if (!_realtimeAlertCtrl!.isClosed) {

      _realtimeAlertCtrl!.add(event);

    }

  }



  static bool _isRelevantToCurrentUser(SosCase c) {

    final u = AuthService.user;

    final prof = AuthService.demoSessionProfile ?? AuthService.currentProfileSync;

    final role = (prof?.role ?? u?.userMetadata?['role'] ?? 'beneficiary').toString().toLowerCase();

    final userId = u?.id ?? prof?.id ?? '';

    final userPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final userName = (prof?.fullName ?? u?.userMetadata?['full_name'] ?? '').toLowerCase();



    // Coordinators & Admins monitor everything

    if (role == 'secretary' || role == 'admin' || role == 'coordinator') return true;



    // Field Executives / Volunteers

    if (role == 'volunteer' || role == 'field_executive' || (prof?.volunteerType != null && prof!.volunteerType!.isNotEmpty)) {

      // NEVER alert Field Executives on unallocated requests!

      final rawVolId = c.assignedVolunteerId ??

          c.raw['assigned_volunteer_id']?.toString() ??

          c.raw['assigned_field_exec_id']?.toString() ?? '';

      final staffPhone = (c.assignedStaffPhone ?? c.raw['assigned_staff_phone']?.toString() ?? '').replaceAll(RegExp(r'\D'), '');

      final staffName = (c.assignedStaffName ?? c.raw['assigned_staff_name']?.toString() ?? '').toLowerCase().trim();



      if (rawVolId.trim().isEmpty && staffPhone.isEmpty && staffName.isEmpty) return false;



      final volId = rawVolId.toLowerCase();

      if (userId.isNotEmpty && (rawVolId == userId || volId.contains(userId.toLowerCase()))) return true;

      if (userPhone.isNotEmpty && (rawVolId == userPhone || volId.contains(userPhone) || (staffPhone.isNotEmpty && (staffPhone == userPhone || staffPhone.contains(userPhone))))) return true;

      if (userName.isNotEmpty && (volId.contains(userName) || (staffName.isNotEmpty && (staffName == userName || staffName.contains(userName))))) return true;

      return false;

    }



    // Beneficiaries (only their own requests)

    final cBenId = c.beneficiaryId.replaceAll(RegExp(r'\D'), '');

    final cBenPhone = c.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');

    final cNotes = c.notes ?? '';

    if ((userId.isNotEmpty && c.beneficiaryId == userId) ||

        (userPhone.isNotEmpty && (cBenId == userPhone || cBenPhone == userPhone || cNotes.contains(userPhone))) ||

        (userName.isNotEmpty && (c.beneficiaryName.toLowerCase() == userName || cNotes.toLowerCase().contains(userName)))) {

      return true;

    }



    // Nominees (or any linked family account)

    if (role.contains('nominee') || userName.contains('nominee')) {

      return true;

    }



    return false;

  }



  static List<SosCase> get cachedLiveQueue {

    if (_cachedCases.isNotEmpty) {

      return _cachedCases

          .where((c) => !(c.caseNumber ?? '').startsWith('REQ-2026-00'))

          .toList();

    }

    final list = _localCases

        .where((c) => !(c.caseNumber ?? '').startsWith('REQ-2026-00'))

        .toList();

    return _applyOverrides(list);

  }



  static Future<void> refreshLiveQueueNow() {

    _queueRefreshRequested = true;

    return _queueRefreshInFlight ??= _drainQueueRefreshes().whenComplete(() {

      _queueRefreshInFlight = null;

    });

  }



  static Future<void> _drainQueueRefreshes() async {

    while (_queueRefreshRequested) {

      _queueRefreshRequested = false;

      await _fetchLiveQueue();

    }

  }



  static Future<void> _fetchLiveQueue() async {

    final revision = _queueRevision;

    try {

      final rows = await Api.get('/sos_cases', useCache: false);

      if (rows is! List) throw const FormatException('Invalid request list');

      // A poll started before a confirmed assignment must not restore pending.

      if (revision != _queueRevision) {

        _queueRefreshRequested = true;

        return;

      }

      final list = <SosCase>[];

      for (final r in rows) {

        try {

          list.add(SosCase.fromJson(Map<String, dynamic>.from(r)));

        } catch (_) {}

      }

      final existingIds = {for (final c in list) c.id};

      // Purge any stale in-memory mock cases that do not exist in the database

      _localCases.removeWhere((lc) =>

          (lc.caseNumber ?? '').startsWith('REQ-2026-00') ||

          !existingIds.contains(lc.id));

      for (final lc in _localCases) {

        if (!existingIds.contains(lc.id)) {

          list.add(lc);

        }

      }

      // This fresh server snapshot supersedes all older local status hints.

      for (final c in list) {

        _localStatusOverrides.remove(c.id);

      }

      final result = list..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

      // Check for real-time sound and alert dispatch

      if (_hasFetchedLiveQueueOnce) {

        for (final c in result) {

          final lastStat = _lastObservedCaseStatuses[c.id];

          final lastVolId = _lastObservedAssignedVolIds[c.id];

          final isNew = !_knownObservedCaseIds.contains(c.id);



          final u = AuthService.user;

          final prof = AuthService.demoSessionProfile ?? AuthService.currentProfileSync;

          final role = (prof?.role ?? u?.userMetadata?['role'] ?? 'beneficiary').toString().toLowerCase();

          final isStaffUser = role == 'volunteer' || role == 'field_executive' || (prof?.volunteerType != null && prof!.volunteerType!.isNotEmpty);



          // Check if this case was newly allocated to the current staff member

          final wasNewlyAllocatedToCurrentStaff = isStaffUser &&

              c.assignedVolunteerId != null &&

              c.assignedVolunteerId!.isNotEmpty &&

              lastVolId != c.assignedVolunteerId &&

              _isRelevantToCurrentUser(c);



          if (isNew) {

            _knownObservedCaseIds.add(c.id);

            _lastObservedCaseStatuses[c.id] = c.status;

            _lastObservedAssignedVolIds[c.id] = c.assignedVolunteerId;

            if (_isRelevantToCurrentUser(c)) {

              emitAlert(RealtimeAlertEvent(

                title: c.isEmergency ? '🚨 Emergency Request Alert' : '📋 New ${c.serviceType} Request',

                body: '${c.displayCaseNumber} · ${c.beneficiaryName}${c.beneficiaryPhone.isNotEmpty ? " (${c.beneficiaryPhone})" : ""}',

                type: c.isEmergency ? 'emergency' : 'new_request',

                sosCase: c,

              ));

            }

          } else if (wasNewlyAllocatedToCurrentStaff) {

            _lastObservedCaseStatuses[c.id] = c.status;

            _lastObservedAssignedVolIds[c.id] = c.assignedVolunteerId;

            emitAlert(RealtimeAlertEvent(

              title: '📋 Case ${c.displayCaseNumber} Allocated to You',

              body: 'Coordinator assigned you to ${c.beneficiaryName} (${c.hospitalName ?? "Hospital"})',

              type: 'assignment',

              sosCase: c,

            ));

          } else if (lastStat != null && lastStat != c.status) {

            _lastObservedCaseStatuses[c.id] = c.status;

            _lastObservedAssignedVolIds[c.id] = c.assignedVolunteerId;

            if (_isRelevantToCurrentUser(c)) {

              final statLabel = caseStatusLabels[c.status] ?? c.status;

              emitAlert(RealtimeAlertEvent(

                title: '🔄 Request ${c.displayCaseNumber} Update',

                body: '$statLabel · ${c.beneficiaryName}',

                type: c.status == 'cancelled'

                    ? 'dropout'

                    : (['discharged', 'completed', 'resolved'].contains(c.status) ? 'completed' : 'update'),

                sosCase: c,

              ));

            }

          } else {

            _lastObservedAssignedVolIds[c.id] = c.assignedVolunteerId;

          }

        }

      } else {

        _knownObservedCaseIds.addAll(result.map((c) => c.id));

        _lastObservedCaseStatuses.addAll({for (var c in result) c.id: c.status});

        _lastObservedAssignedVolIds.addAll({for (var c in result) c.id: c.assignedVolunteerId});

      }



      _cachedCases = result;

      _hasFetchedLiveQueueOnce = true;

      _publishLiveQueue(result);

      liveQueueReady.value = true;

    } catch (_) {

      if (liveQueueReady.value != true) liveQueueReady.value = false;

    }

  }



  static Stream<List<SosCase>> liveQueueStream() {

    if (_liveQueueCtrl == null || _liveQueueCtrl!.isClosed) {

      _liveQueueCtrl = StreamController<List<SosCase>>.broadcast(

        onListen: () {

          _lastPublishedQueue = null;

          _publishLiveQueue(cachedLiveQueue);

          refreshLiveQueueNow();

          _liveQueuePollTimer?.cancel();

          _liveQueuePollTimer = Timer.periodic(const Duration(seconds: 4), (_) {

            refreshLiveQueueNow();

          });

        },

        onCancel: () => _liveQueuePollTimer?.cancel(),

      );

    }

    // NOTE: we intentionally do NOT re-emit cachedLiveQueue on every call here.

    // Doing so caused an infinite rebuild loop (emit -> StreamBuilder rebuild ->

    // inline liveQueueStream() call -> emit ...) that made every page blink.

    // New subscribers get the current data via StreamBuilder(initialData:).

    return _liveQueueCtrl!.stream;

  }



  static List<SosCase> filterVolunteerCases(List<SosCase> all, {String? userId, String? userPhone, String? userName}) {

    final u = AuthService.user;

    final prof = AuthService.demoSessionProfile ?? AuthService._cachedMyProfile;

    final uId = (userId != null && userId.isNotEmpty) ? userId : (u?.id ?? prof?.id ?? '');

    final rawPhone = (userPhone != null && userPhone.isNotEmpty) ? userPhone : (prof?.phone ?? u?.phone ?? '');

    final uPhone = rawPhone.replaceAll(RegExp(r'\D'), '');

    final rawName = (userName != null && userName.isNotEmpty) ? userName : (prof?.fullName ?? u?.userMetadata?['full_name'] ?? '');

    final uName = rawName.toLowerCase();



    return all.where((c) {

      final volId = (c.assignedVolunteerId ?? c.raw['assigned_volunteer_id']?.toString() ?? '').toLowerCase().trim();

      final staffPhone = (c.assignedStaffPhone ?? c.raw['assigned_staff_phone']?.toString() ?? '').replaceAll(RegExp(r'\D'), '');

      final staffName = (c.assignedStaffName ?? c.raw['assigned_staff_name']?.toString() ?? '').toLowerCase().trim();



      // If the case is NOT allocated to any staff/volunteer by Coordinator, it must NEVER appear in volunteer's list!
      // Coordinator must explicitly allocate the case to a Field Executive / Volunteer.
      final isUnassigned = (volId.isEmpty || volId == 'none' || volId == 'null' || volId == 'unassigned') &&
          staffPhone.isEmpty &&
          staffName.isEmpty;
      if (isUnassigned) {
        return false;
      }



      // 1. Direct user ID match

      if (uId.isNotEmpty && (volId == uId.toLowerCase() || volId.contains(uId.toLowerCase()))) {

        return true;

      }

      // 2. Phone match against assigned volunteer ID or assigned staff phone (NEVER check raw notes)

      if (uPhone.isNotEmpty) {
        if (volId.contains(uPhone)) return true;
        if (staffPhone.isNotEmpty && (staffPhone == uPhone || staffPhone.contains(uPhone) || uPhone.contains(staffPhone))) {
          return true;
        }
      }

      // 3. Name match against assigned volunteer ID or assigned staff name (NEVER check raw notes)

      if (uName.isNotEmpty) {
        if (volId.contains(uName)) return true;
        if (staffName.isNotEmpty && (staffName == uName || staffName.contains(uName) || uName.contains(staffName))) {
          return true;
        }
      }

      return false;

    }).toList();

  }



  static Stream<List<SosCase>> volunteerCasesStream({String? userId, String? userPhone, String? userName}) async* {

    yield filterVolunteerCases(cachedLiveQueue, userId: userId, userPhone: userPhone, userName: userName);

    await for (final all in liveQueueStream()) {

      yield filterVolunteerCases(all, userId: userId, userPhone: userPhone, userName: userName);

    }

  }



  static final DateTime _staticFallbackTime = DateTime(2026, 1, 1, 0, 0, 0);



  static String _updatesSig(List<CaseUpdate> list) =>

      list.map((u) => '${u.id}:${u.status}').join('|');



  static Future<List<CaseUpdate>> getCaseUpdates(String caseId) async {

    List<CaseUpdate> list = [];

    try {

      final res = await supa

          .from('case_updates')

          .select()

          .eq('case_id', caseId)

          .order('created_at', ascending: true);

      if (res is List) {

        list = res.map((e) => CaseUpdate.fromJson(Map<String, dynamic>.from(e))).toList();

        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      }

    } catch (_) {}

    try {

      final existingCase = await getCaseById(caseId);

      final notes = existingCase?.notes;

      if (notes != null && notes.contains('[Reopened on ')) {

        final reopenMatches = RegExp(r'\[Reopened on ([^:]+:[^:]+(?:\s*[APap][Mm])?):\s*([^\]]*)\]')

            .allMatches(notes)

            .toList();

        final existingReopenCount = list.where((u) =>

            u.status == 'reopened' ||

            (u.note != null && u.note!.toLowerCase().contains('request reopened'))).length;

        if (reopenMatches.length > existingReopenCount) {

          for (var i = existingReopenCount; i < reopenMatches.length; i++) {

            final m = reopenMatches[i];

            final timeStr = m.group(1)?.trim();

            final reason = m.group(2)?.trim();

            DateTime reopenTime = DateTime.now();

            if (timeStr != null) {

              try {

                reopenTime = DateFormat('dd/MM/yyyy hh:mm a').parse(timeStr);

              } catch (_) {

                try {

                  reopenTime = DateFormat('dd/MM/yyyy HH:mm').parse(timeStr);

                } catch (_) {}

              }

            }

            list.add(

              CaseUpdate(

                id: 'synth-reopen-$caseId-${m.group(0).hashCode}',

                caseId: caseId,

                status: 'reopened',

                note: (reason != null && reason.isNotEmpty)

                    ? 'Request reopened by Coordinator: $reason'

                    : 'Request reopened by Coordinator',

                createdAt: reopenTime,

              ),

            );

          }

          list.sort((a, b) => a.createdAt.compareTo(b.createdAt));

        }

      }

    } catch (_) {}

    return list;

  }



  static Stream<List<CaseUpdate>> updatesStream(String caseId) async* {

    yield await getCaseUpdates(caseId);

    while (true) {

      await Future.delayed(const Duration(seconds: 3));

      yield await getCaseUpdates(caseId);

    }

  }



  static Future<SosCase?> getCaseById(String caseId) async {

    final cached = cachedLiveQueue.where((c) => c.id == caseId || c.caseNumber == caseId).firstOrNull;

    if (cached != null) return cached;

    try {

      final res = await supa.from('sos_cases').select().eq('id', caseId).maybeSingle();

      if (res != null) return SosCase.fromJson(res);

    } catch (_) {}

    return _localCases.where((c) => c.id == caseId || c.caseNumber == caseId).firstOrNull;

  }



  /// Beneficiaries linked to me (as nominee)

  static Future<List<Map<String, dynamic>>> myLinkedBeneficiaries() async {

    final u = AuthService.user;

    final demoProf = AuthService.demoSessionProfile;

    final metaName = (u?.userMetadata?['full_name'] ?? demoProf?.fullName ?? '').toString();

    final phone = (demoProf?.phone ?? u?.userMetadata?['phone'] ?? u?.email ?? '').replaceAll(RegExp(r'\D'), '');



    final list = <Map<String, dynamic>>[];

    final seenBenIds = <String>{};



    // 1. Query nominee_links table

    try {

      if (u != null) {

        final rows = await supa

            .from('nominee_links')

            .select('beneficiary_id, relationship, '

                'beneficiaries(beneficiary_code, blood_group, age, sex, family_doctor_name, family_doctor_phone, regular_hospital, existing_diseases, '

                'profiles!beneficiaries_id_fkey(full_name, phone, photo_url, address))')

            .eq('nominee_id', u.id);

        if (rows is List && rows.isNotEmpty) {

          for (final r in rows) {

            final benId = r['beneficiary_id']?.toString() ?? '';

            if (benId.isNotEmpty && !seenBenIds.contains(benId)) {

              seenBenIds.add(benId);

              list.add(Map<String, dynamic>.from(r));

            }

          }

        }

      }

    } catch (_) {}



    // 2. Query emergency_contacts table by nominee phone

    try {

      if (phone.isNotEmpty) {

        final cleanP = phone.replaceAll(RegExp(r'\D'), '');

        final contacts = await supa

            .from('emergency_contacts')

            .select('beneficiary_id, relationship, name, phone')

            .or('phone.eq.$cleanP,phone.eq.+91$cleanP,phone.eq.$phone');

        if (contacts is List && contacts.isNotEmpty) {

          for (final c in contacts) {

            final benId = c['beneficiary_id']?.toString() ?? '9344538722';

            if (seenBenIds.contains(benId)) continue;

            seenBenIds.add(benId);



            String benName = 'Beneficiary';

            String benPhone = benId;

            String benPhoto = '';

            String benBloodGroup = '';

            String benCode = '';

            String benAddress = '';

            dynamic benAge;

            String benSex = '';

            String benDoctor = '';

            String benDoctorPhone = '';

            String benHospital = '';

            dynamic benDiseases;

            try {

              final bp = await supa.from('profiles').select('full_name, phone, photo_url, address').eq('id', benId).maybeSingle();

              if (bp != null) {

                benName = bp['full_name'] ?? benName;

                benPhone = bp['phone'] ?? benPhone;

                benPhoto = bp['photo_url'] ?? '';

                benAddress = bp['address']?.toString() ?? '';

              }

            } catch (_) {}

            try {

              final bb = await supa.from('beneficiaries').select('beneficiary_code, blood_group, age, sex, family_doctor_name, family_doctor_phone, regular_hospital, existing_diseases').eq('id', benId).maybeSingle();

              if (bb != null) {

                benBloodGroup = bb['blood_group']?.toString() ?? '';

                benCode = bb['beneficiary_code']?.toString() ?? '';

                benAge = bb['age'];

                benSex = bb['sex']?.toString() ?? '';

                benDoctor = bb['family_doctor_name']?.toString() ?? '';

                benDoctorPhone = bb['family_doctor_phone']?.toString() ?? '';

                benHospital = bb['regular_hospital']?.toString() ?? '';

                benDiseases = bb['existing_diseases'];

              }

            } catch (_) {}

            list.add({

              'beneficiary_id': benId,

              'relationship': c['relationship'] ?? 'Family Nominee',

              'beneficiaries': {

                if (benCode.isNotEmpty) 'beneficiary_code': benCode,

                if (benBloodGroup.isNotEmpty) 'blood_group': benBloodGroup,

                if (benAge != null) 'age': benAge,

                if (benSex.isNotEmpty) 'sex': benSex,

                if (benDoctor.isNotEmpty) 'family_doctor_name': benDoctor,

                if (benDoctorPhone.isNotEmpty) 'family_doctor_phone': benDoctorPhone,

                if (benHospital.isNotEmpty) 'regular_hospital': benHospital,

                if (benDiseases != null) 'existing_diseases': benDiseases,

                'profiles': {

                  'full_name': benName,

                  'phone': benPhone,

                  'photo_url': benPhoto,

                  if (benAddress.isNotEmpty) 'address': benAddress,

                }

              }

            });

          }

        }

      }

    } catch (_) {}



    if (list.isNotEmpty) return list;



    // 3. Fallback demo mappings for test/demo accounts ONLY if DB list is completely empty

    final isGokul = phone.endsWith('733') || phone.contains('9344538733') || metaName.contains('Gokul');

    if (isGokul && !seenBenIds.contains('9344538711')) {

      seenBenIds.add('9344538711');

      list.add({

        'beneficiary_id': '9344538711',

        'relationship': 'Son (Gokul)',

        'beneficiaries': {

          'beneficiary_code': 'ABH-2026-0017',

          'blood_group': 'A-',

          'profiles': {'full_name': 'Ganesh', 'phone': '9344538711'}

        }

      });

    }



    if ((phone.endsWith('722') || phone.contains('9344538722') ||

        phone.endsWith('230') || phone.contains('7896541230') ||

        phone.endsWith('008') || phone.contains('9000000008')) && !seenBenIds.contains('8870004020')) {

      String rel = 'Daughter';

      if (phone.contains('7896541230') || phone.endsWith('230')) {

        rel = 'Son (Gopi)';

      } else if (phone.contains('9344538722') || phone.endsWith('722')) {

        rel = 'Self (Bharath)';

      } else if (phone.contains('9000000008') || phone.endsWith('008')) {

        rel = 'Son (Karthik A.)';

      }

      seenBenIds.add('8870004020');

      list.add({

        'beneficiary_id': '8870004020',

        'relationship': rel,

        'beneficiaries': {

          'beneficiary_code': 'ABH-2026-0006',

          'blood_group': 'O+ Positive',

          'profiles': {'full_name': 'Bharath', 'phone': '9344538722'}

        }

      });

    }



    return list;

  }

}



/// ─────────────────────── PAYMENTS ───────────────────────

class PaymentService {

  static final List<Map<String, dynamic>> _inMemoryPayments = [];



  static Future<void> clearAllPayments() async {

    _inMemoryPayments.clear();

    try {

      final prefs = await SharedPreferences.getInstance();

      await prefs.remove('saved_payments_list');

    } catch (_) {}

  }



  static Future<void> _saveLocalPayments() async {

    try {

      final prefs = await SharedPreferences.getInstance();

      await prefs.setString('saved_payments_list', jsonEncode(_inMemoryPayments));

    } catch (_) {}

  }



  static Future<void> _loadLocalPayments() async {

    try {

      final prefs = await SharedPreferences.getInstance();

      final str = prefs.getString('saved_payments_list');

      if (str != null && str.isNotEmpty) {

        final List list = jsonDecode(str);

        for (final item in list) {

          if (item is Map<String, dynamic>) {

            final id = item['id']?.toString() ?? '';

            if (id.startsWith('pay_demo_')) continue;

            final existingIds = {for (final p in _inMemoryPayments) p['id']?.toString()};

            if (!existingIds.contains(id)) {

              _inMemoryPayments.add(item);

            }

          }

        }

      }

    } catch (_) {}

  }



  static Future<String> createPayment({

    required double amount,

    required String method,

    String? caseId,

    String? note,

  }) async {

    final payId = 'pay_${DateTime.now().millisecondsSinceEpoch}';

    final u = AuthService.user;

    final userName = AuthService.currentProfileSync?.fullName ?? AuthService._demoSessionProfile?.fullName ?? (u?.userMetadata?['full_name'] as String?) ?? 'Bharath';

    final userPhone = AuthService.currentProfileSync?.phone ?? AuthService._demoSessionProfile?.phone ?? u?.phone ?? '9344538722';



    final newPayment = {

      'id': payId,

      'beneficiary_id': u?.id ?? 'ben_1',

      'case_id': caseId,

      'amount': amount,

      'method': method,

      'note': note ?? 'Elder Care Support Donation',

      'status': 'success',

      'created_at': DateTime.now().toIso8601String(),

      'profiles': {'full_name': userName, 'phone': userPhone},

    };



    _inMemoryPayments.insert(0, newPayment);

    await _saveLocalPayments();



    try {

      final payload = <String, dynamic>{

        'amount': amount,

        'method': method,

        'note': note,

        'status': 'success',

      };

      if (u != null && u.id.isNotEmpty && !u.id.startsWith('ben_') && !u.id.startsWith('demo_')) {

        payload['beneficiary_id'] = u.id;

      }

      if (caseId != null && caseId.isNotEmpty) {

        payload['case_id'] = caseId;

      }

      await supa.from('payments').insert(payload);

    } catch (_) {}



    return payId;

  }



  static Future<void> markSuccess(String paymentId,

      {String? razorpayPaymentId}) async {

    final idx = _inMemoryPayments.indexWhere((p) => p['id'] == paymentId);

    if (idx >= 0) {

      _inMemoryPayments[idx]['status'] = 'success';

      _inMemoryPayments[idx]['razorpay_payment_id'] = razorpayPaymentId;

      await _saveLocalPayments();

    }

    try {

      await supa.from('payments').update({

        'status': 'success',

        'razorpay_payment_id': razorpayPaymentId,

      }).eq('id', paymentId);

    } catch (_) {}

  }



  static Future<void> markFailed(String paymentId) async {

    final idx = _inMemoryPayments.indexWhere((p) => p['id'] == paymentId);

    if (idx >= 0) {

      _inMemoryPayments[idx]['status'] = 'failed';

      await _saveLocalPayments();

    }

    try {

      await supa.from('payments').update({'status': 'failed'}).eq('id', paymentId);

    } catch (_) {}

  }



  static Future<List<Map<String, dynamic>>> getPayments() async {

    try {

      final rows = await supa

          .from('payments')

          .select('*, profiles:beneficiary_id(full_name, phone)')

          .order('created_at', ascending: false);

      if (rows is List) {

        final list = List<Map<String, dynamic>>.from(rows.map((e) => Map<String, dynamic>.from(e)));

        for (final p in list) {

          final prof = p['profiles'] is Map ? Map<String, dynamic>.from(p['profiles']) : <String, dynamic>{};

          final phone = (prof['phone'] ?? p['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

          String name = (prof['full_name'] ?? p['donor_name'] ?? '').toString();



          if (name.isEmpty || name == 'Nominee' || name == 'Nominee User' || name.startsWith('Nominee (')) {

            if (phone.endsWith('733') || phone.contains('9344538733')) {

              name = 'Suresh (Son)';

            } else if (phone.endsWith('722') || phone.contains('9344538722')) {

              name = 'Bharath';

            } else if (phone.endsWith('230') || phone.contains('7896541230')) {

              name = 'Gopi (Son)';

            } else if (phone.endsWith('008') || phone.contains('9000000008')) {

              name = 'Karthik A. (Son)';

            } else if (phone.endsWith('4020') || phone.contains('8870004020')) {

              name = 'Bharath Kumar';

            }

          }

          if (name.isNotEmpty) {

            prof['full_name'] = name;

            p['profiles'] = prof;

          }

        }

        return list;

      }

    } catch (_) {}



    // Fallback only on DB error

    await _loadLocalPayments();

    final combined = List<Map<String, dynamic>>.from(_inMemoryPayments);

    for (final p in combined) {

      final prof = p['profiles'] is Map ? Map<String, dynamic>.from(p['profiles']) : <String, dynamic>{};

      final phone = (prof['phone'] ?? p['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

      String name = (prof['full_name'] ?? p['donor_name'] ?? '').toString();



      if (name.isEmpty || name == 'Nominee' || name == 'Nominee User' || name.startsWith('Nominee (')) {

        if (phone.endsWith('733') || phone.contains('9344538733')) {

          name = 'Suresh (Son)';

        } else if (phone.endsWith('722') || phone.contains('9344538722')) {

          name = 'Bharath';

        } else if (phone.endsWith('230') || phone.contains('7896541230')) {

          name = 'Gopi (Son)';

        } else if (phone.endsWith('008') || phone.contains('9000000008')) {

          name = 'Karthik A. (Son)';

        } else if (phone.endsWith('4020') || phone.contains('8870004020')) {

          name = 'Bharath Kumar';

        }

      }

      if (name.isNotEmpty) {

        prof['full_name'] = name;

        p['profiles'] = prof;

      }

    }



    combined.sort((a, b) {

      final da = DateTime.tryParse(a['created_at']?.toString() ?? '') ?? DateTime.now();

      final db = DateTime.tryParse(b['created_at']?.toString() ?? '') ?? DateTime.now();

      return db.compareTo(da);

    });



    return combined;

  }

}



/// ─────────────────────── LIVE LOCATION ───────────────────────

/// Field executives share GPS while on duty; coordinator/admin/nominee track it.

class LocationService {

  /// Location permission disabled to prevent OS app closures on Android.

  static Future<Position?> safeGetCurrentPosition({LocationAccuracy accuracy = LocationAccuracy.medium}) async {

    return null;

  }



  /// Push one location update for the logged-in field executive.

  static Future<void> updateMyLocation(double lat, double lng) async {

    await supa.from('volunteers').update({

      'current_lat': lat,

      'current_lng': lng,

      'location_updated_at': DateTime.now().toUtc().toIso8601String(),

    }).eq('id', AuthService.user!.id);

  }



  /// Live stream of a single volunteer's row (lat/lng/updated_at).

  static Stream<Map<String, dynamic>?> volunteerLocationStream(

          String volunteerId) =>

      supa

          .from('volunteers')

          .stream(primaryKey: ['id'])

          .eq('id', volunteerId)

          .map((rows) => rows.isEmpty ? null : rows.first);



  /// All field executives with their last-known location (coordinator/admin).

  static Stream<List<Map<String, dynamic>>> allFieldExecLocations() => supa

      .from('volunteers')

      .stream(primaryKey: ['id'])

      .map((rows) => rows);

}



/// ─────────────────────── REALTIME ALERTS & NOTIFICATIONS ───────────────────────

class RealtimeAlertEvent {

  final String title;

  final String body;

  final String type; // 'emergency', 'new_request', 'update', 'dropout', 'completed'

  final SosCase? sosCase;

  final DateTime timestamp;



  RealtimeAlertEvent({

    required this.title,

    required this.body,

    this.type = 'update',

    this.sosCase,

    DateTime? timestamp,

  }) : timestamp = timestamp ?? DateTime.now();

}



class NotificationService {

  static final Set<String> additionalTargetIds = {};

  static final Set<String> locallyReadIds = {};

  static Stream<List<AppNotification>>? _memoizedStream;

  static String? _lastMemoKey;

  static List<AppNotification>? _cachedNotifications;

  static List<AppNotification>? get cachedNotifications => _cachedNotifications;



  static void addLinkedTargetIds(Iterable<String> ids) {

    additionalTargetIds.addAll(ids.where((id) => id.trim().isNotEmpty));

    _memoizedStream = null;

  }



  static Stream<List<AppNotification>> stream({bool refresh = false}) {

    final u = AuthService.user;

    final prof = AuthService.demoSessionProfile ?? AuthService.currentProfileSync;

    final rawPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final p10 = rawPhone.length == 12 && rawPhone.startsWith('91') ? rawPhone.substring(2) : rawPhone;

    final p12 = rawPhone.length == 10 ? '91$rawPhone' : rawPhone;

    final userId = u?.id ?? prof?.id ?? (p10.isNotEmpty ? 'user_$p10' : '');



    final key = '$userId|$rawPhone|${additionalTargetIds.length}';

    if (!refresh && _memoizedStream != null && _lastMemoKey == key) {

      return _memoizedStream!;

    }

    if (_lastMemoKey != key) _cachedNotifications = null;

    _lastMemoKey = key;



    if (userId.isEmpty && rawPhone.isEmpty && additionalTargetIds.isEmpty) {

      _memoizedStream = Stream<List<AppNotification>>.value(const []).asBroadcastStream();

      return _memoizedStream!;

    }

    _memoizedStream = supa

        .from('notifications')

        .order('created_at', ascending: false)

        .stream(primaryKey: ['id'], emitErrors: true)

        .map((rows) {

          final targetIds = <String>{

            if (userId.isNotEmpty) userId,

            if (rawPhone.isNotEmpty) rawPhone,

            if (p10.isNotEmpty) ...[p10, 'user_$p10'],

            if (p12.isNotEmpty) ...[p12, 'user_$p12'],

            if (u?.id != null) u!.id,

            if (prof?.id != null) prof!.id,

            ...additionalTargetIds,

          };

          final filtered = rows.where((r) {

            final uid = r['user_id']?.toString() ?? '';

            return targetIds.contains(uid);

          }).toList();

          final result = filtered.map((r) {

            final n = AppNotification.fromJson(r);

            if (locallyReadIds.contains(n.id)) {

              return AppNotification(

                id: n.id,

                title: n.title,

                body: n.body,

                caseId: n.caseId,

                isRead: true,

                createdAt: n.createdAt,

              );

            }

            return n;

          }).toList();

          if (_lastMemoKey == key) _cachedNotifications = result;

          return result;

        }).asBroadcastStream();

    return _memoizedStream!;

  }



  static Future<void> markRead(String id, {String? caseId}) async {

    locallyReadIds.add(id);

    try {

      await supa.from('notifications').update({'is_read': 1}).eq('id', id);

      if (caseId != null && caseId.isNotEmpty) {

        await supa.from('notifications').update({'is_read': 1}).eq('case_id', caseId);

      }

    } catch (_) {}

  }



  static Future<void> markAsRead(String id, {String? caseId}) => markRead(id, caseId: caseId);



  static Future<void> markAllAsRead() async {

    final u = AuthService.user;

    final prof = AuthService.demoSessionProfile;

    final phone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final userId = u?.id ?? prof?.id ?? (phone.isNotEmpty ? 'user_$phone' : '');

    final targetIds = {

      if (userId.isNotEmpty) userId,

      if (phone.isNotEmpty) phone,

      if (phone.isNotEmpty) 'user_$phone',

      if (u?.id != null) u!.id,

      if (prof?.id != null) prof!.id,

      ...additionalTargetIds,

    };

    for (final tid in targetIds) {

      try {

        await supa.from('notifications').update({'is_read': 1}).eq('user_id', tid);

      } catch (_) {}

    }

  }



  static Future<void> clearAll() async {

    final u = AuthService.user;

    final prof = AuthService.demoSessionProfile;

    final phone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    final userId = u?.id ?? prof?.id ?? (phone.isNotEmpty ? 'user_$phone' : '');

    final targetIds = {

      if (userId.isNotEmpty) userId,

      if (phone.isNotEmpty) phone,

      if (phone.isNotEmpty) 'user_$phone',

      if (u?.id != null) u!.id,

      if (prof?.id != null) prof!.id,

    };

    for (final tid in targetIds) {

      try {

        await supa.from('notifications').delete().eq('user_id', tid);

      } catch (_) {}

    }

  }



  static Future<void> sendNotification({

    required String userId,

    required String title,

    required String body,

    String? caseId,

  }) async {

    if (userId.isEmpty) return;

    final id = 'notif_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(99999)}';

    try {

      await supa.from('notifications').insert({

        'id': id,

        'user_id': userId,

        'title': title,

        'body': body,

        if (caseId != null) 'case_id': caseId,

        'is_read': false,

      });

    } catch (_) {}



    try {

      final cleanTarget = userId.replaceAll('user_', '');

      Api.post('/whatsapp/send', {

        'phone': cleanTarget,

        'name': 'User',

        'message': body,

        'notification': {

          'title': title,

          'body': body,

          'case_id': caseId,

        },

      }).catchError((_) {});

    } catch (_) {}

  }



  static Future<void> notifyCaseStakeholders({

    required SosCase c,

    required String title,

    required String body,

    bool isEmergency = false,

  }) async {

    final isInitialCreation = c.status.toLowerCase() == 'triggered' || c.status.toLowerCase() == 'volunteer_assigned';

    final currentUserRole = (AuthService.demoSessionProfile?.role ?? AuthService.user?.userMetadata?['role'] ?? '').toString().toLowerCase();

    final isFieldStaff = currentUserRole == 'volunteer' || currentUserRole == 'field_executive';



    // 1. Play audio & show browser notification (skip for field staff on unallocated request creation)

    if (!isFieldStaff || !isInitialCreation) {

      if (isEmergency) {

        SoundService.playAlert();

      } else {

        SoundService.playUpdateChime();

      }

      SoundService.showBrowserNotification(title, body);

    }



    // 2. Notify Beneficiary in-app. Lifecycle WhatsApp messages are sent by the API.

    if (c.beneficiaryId.isNotEmpty) {

      sendNotification(userId: c.beneficiaryId, title: title, body: body, caseId: c.id);

      if (c.beneficiaryPhone.isNotEmpty && c.beneficiaryPhone != c.beneficiaryId) {

        sendNotification(userId: c.beneficiaryPhone, title: title, body: body, caseId: c.id);

      }

    }



    // 3. Notify Nominees linked to this Beneficiary (via nominee_links and emergency_contacts)

    try {

      final links = await supa

          .from('nominee_links')

          .select('nominee_id, nominee_phone')

          .eq('beneficiary_id', c.beneficiaryId);

      if (links is List) {

        for (final l in links) {

          if (l is Map) {

            final nId = l['nominee_id']?.toString();

            final nPhone = l['nominee_phone']?.toString().replaceAll(RegExp(r'\D'), '');

            if (nId != null && nId.isNotEmpty) {

              sendNotification(userId: nId, title: '🔔 Family Alert: $title', body: body, caseId: c.id);

            }

            if (nPhone != null && nPhone.isNotEmpty) {

              sendNotification(userId: nPhone, title: '🔔 Family Alert: $title', body: body, caseId: c.id);

              sendNotification(userId: 'user_$nPhone', title: '🔔 Family Alert: $title', body: body, caseId: c.id);

            }

          }

        }

      }

    } catch (_) {}



    try {

      final ecs = await supa

          .from('emergency_contacts')

          .select('phone')

          .eq('beneficiary_id', c.beneficiaryId);

      if (ecs is List) {

        for (final ec in ecs) {

          if (ec is Map) {

            final ecPhone = (ec['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

            if (ecPhone.isNotEmpty) {

              sendNotification(userId: ecPhone, title: '🔔 Family Alert: $title', body: body, caseId: c.id);

              sendNotification(userId: 'user_$ecPhone', title: '🔔 Family Alert: $title', body: body, caseId: c.id);

            }

          }

        }

      }

    } catch (_) {}



    // 4. Notify Assigned Field Executive / Volunteer (ONLY after case is explicitly assigned/allocated by Coordinator, NEVER on initial creation!)

    if (!isInitialCreation && c.assignedVolunteerId != null && c.assignedVolunteerId!.isNotEmpty) {

      sendNotification(userId: c.assignedVolunteerId!, title: title, body: body, caseId: c.id);

      final rawStaffPhone = (c.raw['assigned_staff_phone'] ?? c.raw['volunteer_phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');

      if (rawStaffPhone.isNotEmpty) {

        sendNotification(userId: rawStaffPhone, title: title, body: body, caseId: c.id);

        sendNotification(userId: 'user_$rawStaffPhone', title: title, body: body, caseId: c.id);

      }

    }



    // 5. Notify Coordinators & Admins

    try {

      final staffRows = await supa.from('profiles').select('id, role');

      if (staffRows is List) {

        for (final s in staffRows) {

          if (s is Map && s['id'] != null) {

            final sRole = s['role']?.toString().toLowerCase() ?? '';

            if (sRole == 'secretary' || sRole == 'admin' || sRole == 'coordinator') {

              sendNotification(userId: s['id'].toString(), title: title, body: body, caseId: c.id);

            }

          }

        }

      }

    } catch (_) {}



    // Note: Staff (Field Executives & Volunteers) are only notified in Step 4 above

    // once the Coordinator explicitly assigns/allocates the request to them.

  }

}



/// ─────────────────────── WHATSAPP SERVICE (AUTOMATED NOTIFICATIONS) ───────────────────────

class WhatsAppService {

  static Future<bool> sendWhatsApp({

    required String phone,

    required String name,

    required String message,

    required String event,

    required Map<String, String> values,

  }) async {

    final clean = phone.replaceAll(RegExp(r'\D'), '');

    if (clean.length < 10) return false;

    try {

      final res = await Api.post('/whatsapp/send', {

        'phone': clean,

        'name': name,

        'message': message,

        'event': event,

        'values': values,

      });

      return res != null && (res['success'] == true || res['status'] == 'success');

    } catch (e) {

      debugPrint('WhatsAppService error: $e');

      return false;

    }

  }



  static Future<void> sendWelcome({

    required String phone,

    required String fullName,

    String? beneficiaryCode,

  }) async {

    final clean = phone.replaceAll(RegExp(r'\D'), '');

    if (clean.length < 10) return;

    final bCode = (beneficiaryCode != null && beneficiaryCode.isNotEmpty)

        ? beneficiaryCode

        : 'BEN-${DateTime.now().year}';

    final name = fullName.trim().isNotEmpty ? fullName.trim() : 'Valued Member';

    final msg = 'Welcome to ABHAYAM Elder Care\n'

        'Dear $name,\n\n'

        'Thank you for registering with ABHAYAM Elder Healthcare & Support Network.\n\n'

        'Your registration is complete:\n'

        '• Beneficiary Name: $name\n'

        '• Registered Mobile: $clean\n'

        '• Membership ID: $bCode\n\n'

        'You can now access Emergency REQ, hospital coordination, and elder care services anytime.\n'

        '24/7 Helpline: +91 95146 92026 | ABHAYAM Foundation';



    await sendWhatsApp(phone: clean, name: name, message: msg,

        event: 'welcome', values: {'beneficiary_code': bCode});

  }



  static Future<void> sendServiceRequestCreated({

    required String phone,

    required String name,

    required String caseNumber,

    required String serviceType,

    String? hospitalName,

  }) async {

    final clean = phone.replaceAll(RegExp(r'\D'), '');

    if (clean.length < 10) return;

    final hName = (hospitalName != null && hospitalName.isNotEmpty) ? hospitalName : 'PSG Hospitals';

    final now = DateTime.now();

    final dateStr = '${now.day} ${_monthName(now.month)} ${now.year}';

    final bName = name.trim().isNotEmpty ? name.trim() : 'Valued Beneficiary';

    final msg = 'ABHAYAM Request Confirmed\n'

        'Dear $bName,\n\n'

        'Your healthcare service request has been successfully registered with ABHAYAM. Our medical coordination team is attending to your request.\n\n'

        '📋 Request ID: $caseNumber\n'

        '🏥 Service Type: $serviceType\n'

        '🏥 Hospital Hub: $hName\n'

        '📅 Date: $dateStr\n\n'

        'Our assigned Field Executive will contact and assist you shortly.\n\n'

        '24/7 Helpline: +91 95146 92026 | ABHAYAM';



    await sendWhatsApp(phone: clean, name: bName, message: msg,

        event: 'request_created', values: {

          'case_number': caseNumber, 'service_type': serviceType,

          'hospital_name': hName, 'request_date': dateStr,

        });

  }



  static Future<void> sendNomineeAlert({

    required String nomineePhone,

    required String nomineeName,

    required String beneficiaryName,

    required String caseNumber,

    String? hospitalName,

  }) async {

    final clean = nomineePhone.replaceAll(RegExp(r'\D'), '');

    if (clean.length < 10) return;

    final hName = (hospitalName != null && hospitalName.isNotEmpty) ? hospitalName : 'PSG Hospitals';

    final nName = nomineeName.trim().isNotEmpty ? nomineeName.trim() : 'Family Member';

    final msg = '🚨 ABHAYAM Family Alert\n'

        'Dear $nName,\n\n'

        'A healthcare care request ($caseNumber) has been initiated for your elder $beneficiaryName at $hName.\n\n'

        'ABHAYAM medical support team is actively assisting them.\n'

        'Track live progress: https://app.abhayam.in\n\n'

        '24/7 Helpline: +91 95146 92026 | ABHAYAM';



    await sendWhatsApp(phone: clean, name: nName, message: msg,

        event: 'nominee_request_created', values: {

          'beneficiary_name': beneficiaryName, 'case_number': caseNumber,

          'hospital_name': hName,

        });

  }



  static String _monthName(int month) {

    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

    return (month >= 1 && month <= 12) ? m[month - 1] : '';

  }

}



/// ─────────────────────── SOUND SERVICE ───────────────────────

class SoundService {

  static void playAlert() {

    try {

      playAlertTonePlatform();

    } catch (_) {}

  }



  static void playUpdateChime() {

    try {

      playUpdateTonePlatform();

    } catch (_) {}

  }



  static void showBrowserNotification(String title, String body) {

    try {

      showBrowserPushNotificationPlatform(title, body);

    } catch (_) {}

  }



  static void requestPermission() {

    try {

      requestNotificationPermissionPlatform();

    } catch (_) {}

  }

}



/// ─────────────────────── EMAIL SERVICE (HOSTINGER SMTP) ───────────────────────

class EmailService {

  static Future<bool> sendEmail({

    required String to,

    required String subject,

    required String message,

    String? toName,

    String? badge,

    String? badgeColor,

    String? headline,

  }) async {

    try {

      final res = await Api.post('/mail/send', {

        'to': to,

        'to_name': toName,

        'subject': subject,

        'message': message,

        'badge': badge ?? 'NOTIFICATION',

        'badge_color': badgeColor ?? '#1E40AF',

        'headline': headline ?? subject,

      });

      return res is Map && res['success'] == true;

    } catch (_) {

      return false;

    }

  }



  static Future<bool> sendAlertEmail({

    required String caseNumber,

    required String serviceType,

    required String patientName,

    required String patientPhone,

    required String hospitalName,

    required String reason,

    String? recipientEmail,

  }) async {

    try {

      final res = await Api.post('/mail/alert', {

        'to': recipientEmail ?? 'admin@abhayam.in',

        'case_number': caseNumber,

        'service_type': serviceType,

        'patient_name': patientName,

        'patient_phone': patientPhone,

        'hospital_name': hospitalName,

        'reason': reason,

      });

      return res is Map && res['success'] == true;

    } catch (_) {

      return false;

    }

  }



  static Future<bool> sendCredentials({

    required String to,

    required String fullName,

    required String role,

    required String phone,

    required String password,

  }) async {

    try {

      final res = await Api.post('/mail/credentials', {

        'to': to,

        'full_name': fullName,

        'role': role,

        'phone': phone,

        'password': password,

      });

      return res is Map && res['success'] == true;

    } catch (_) {

      return false;

    }

  }



  static Future<bool> sendWelcomeOnly({

    required String to,

    required String fullName,

    required String phone,

    String? role,

  }) async {

    try {

      final res = await Api.post('/mail/welcome_user', {

        'to': to,

        'full_name': fullName,

        'phone': phone,

        if (role != null) 'role': role,

      });

      return res is Map && res['success'] == true;

    } catch (_) {

      return false;

    }

  }



  static Future<void> sendWelcomeCredentials({

    required String to,

    required String fullName,

    required String role,

    required String phone,

    required String password,

  }) async {

    // 1. Send Welcome Email separately

    sendWelcomeOnly(to: to, fullName: fullName, phone: phone, role: role);

    // 2. Send Login Credentials Email separately

    sendCredentials(to: to, fullName: fullName, role: role, phone: phone, password: password);

  }

}



class TeleConsultationService {

  static final _appointmentsCtrl = StreamController<List<TeleConsultation>>.broadcast();

  static List<TeleConsultation> _cachedAppointments = [];

  static Timer? _pollTimer;



  static Stream<List<TeleConsultation>> stream() {

    startPolling();

    return _appointmentsCtrl.stream;

  }



  static List<TeleConsultation> get cachedAppointments => List.unmodifiable(_cachedAppointments);



  static void startPolling({String? beneficiaryId, String? doctorId, Duration interval = const Duration(seconds: 3)}) {

    if (_pollTimer != null && _pollTimer!.isActive) return;

    fetchAppointments(beneficiaryId: beneficiaryId, doctorId: doctorId);

    _pollTimer = Timer.periodic(interval, (_) {

      fetchAppointments(beneficiaryId: beneficiaryId, doctorId: doctorId);

    });

  }



  static void stopPolling() {

    _pollTimer?.cancel();

    _pollTimer = null;

  }



  static Future<List<DoctorProfile>> getDoctors() async {

    try {

      final res = await Api.get('/doctors');

      if (res is List) {

        return res.map((j) => DoctorProfile.fromJson(Map<String, dynamic>.from(j as Map))).toList();

      }

    } catch (_) {}

    return [];

  }



  static Future<DoctorProfile> createDoctor({

    required String fullName,

    required String phone,

    required String password,

    String? email,

    String? specialty,

    String? qualification,

    String? hospitalName,

    String? photoUrl,

  }) async {

    final res = await Api.post('/doctors', {

      'full_name': fullName.trim(),

      'phone': phone.replaceAll(RegExp(r'\D'), ''),

      'password': password.trim(),

      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),

      if (specialty != null && specialty.trim().isNotEmpty) 'specialty': specialty.trim(),

      if (qualification != null && qualification.trim().isNotEmpty) 'qualification': qualification.trim(),

      if (hospitalName != null && hospitalName.trim().isNotEmpty) 'hospital_name': hospitalName.trim(),

      if (photoUrl != null && photoUrl.trim().isNotEmpty) 'photo_url': photoUrl.trim(),

    });

    if (res is Map && res.containsKey('error')) {

      throw Exception(res['error']);

    }

    return DoctorProfile.fromJson(Map<String, dynamic>.from(res as Map));

  }



  static Future<DoctorProfile> updateDoctor({

    required String id,

    String? fullName,

    String? phone,

    String? password,

    String? email,

    String? specialty,

    String? qualification,

    String? hospitalName,

    String? photoUrl,

    bool? isActive,

  }) async {

    final res = await Api.patch('/doctors?id=$id', {

      'id': id,

      if (fullName != null) 'full_name': fullName.trim(),

      if (phone != null) 'phone': phone.replaceAll(RegExp(r'\D'), ''),

      if (password != null && password.trim().isNotEmpty) 'password': password.trim(),

      if (email != null) 'email': email.trim(),

      if (specialty != null) 'specialty': specialty.trim(),

      if (qualification != null) 'qualification': qualification.trim(),

      if (hospitalName != null) 'hospital_name': hospitalName.trim(),

      if (photoUrl != null) 'photo_url': photoUrl.trim(),

      if (isActive != null) 'is_active': isActive ? 1 : 0,

    });

    if (res is Map && res.containsKey('error')) {

      throw Exception(res['error']);

    }

    return DoctorProfile.fromJson(Map<String, dynamic>.from(res as Map));

  }



  static Future<bool> deleteDoctor(String id) async {

    final res = await Api.delete('/doctors?id=$id');

    return res is Map && res['success'] == true;

  }



  static Future<List<Map<String, dynamic>>> getSlots({

    required String doctorId,

    required String date,

  }) async {

    try {

      final ts = DateTime.now().millisecondsSinceEpoch;

      final res = await Api.get('/tele_consultations/slots?doctor_id=$doctorId&date=$date&_t=$ts', useCache: false);

      if (res is Map && res['slots'] is List) {

        return (res['slots'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

      }

    } catch (_) {}

    return [];

  }



  static Future<bool> toggleSlotAvailability({

    required String doctorId,

    required String date,

    required String slotTime,

  }) async {

    try {

      final res = await Api.post('/tele_consultations/toggle_slot', {

        'doctor_id': doctorId,

        'date': date,

        'slot_time': slotTime,

      });

      return res is Map && res['success'] == true;

    } catch (_) {

      return false;

    }

  }



  static Future<bool> bulkSetSlots({

    required String doctorId,

    required String date,

    required String action,

  }) async {

    try {

      final res = await Api.post('/tele_consultations/set_slots_bulk', {

        'doctor_id': doctorId,

        'date': date,

        'action': action,

      });

      return res is Map && res['success'] == true;

    } catch (_) {

      return false;

    }

  }



  static Future<TeleConsultation> requestConsultation({

    required String beneficiaryId,

    required String reason,

    String? preferredSlot,

  }) async {

    final res = await Api.post('/tele_consultations', {

      'beneficiary_id': beneficiaryId,

      'reason': reason.trim(),

      if (preferredSlot != null && preferredSlot.trim().isNotEmpty) 'preferred_slot': preferredSlot.trim(),

      'status': 'pending',

    });

    if (res is Map && res.containsKey('id')) {

      final tc = TeleConsultation.fromJson(Map<String, dynamic>.from(res));

      _cachedAppointments.insert(0, tc);

      _appointmentsCtrl.add(_cachedAppointments);

      return tc;

    }

    throw Exception('Failed to request tele-consultation.');

  }



  static Future<TeleConsultation> scheduleConsultation({

    required String id,

    required String doctorId,

    required String doctorName,

    required String doctorPhone,

    String? doctorEmail,

    String? hospitalName,

    required String appointmentDate,

    required String slotTime,

    String? meetLink,

  }) async {

    final res = await Api.patch('/tele_consultations?id=$id', {

      'doctor_id': doctorId,

      'doctor_name': doctorName,

      'doctor_phone': doctorPhone,

      if (doctorEmail != null && doctorEmail.trim().isNotEmpty) 'doctor_email': doctorEmail.trim(),

      if (hospitalName != null && hospitalName.trim().isNotEmpty) 'hospital_name': hospitalName.trim(),

      'appointment_date': appointmentDate,

      'slot_time': slotTime,

      if (meetLink != null && meetLink.trim().isNotEmpty) 'meet_link': meetLink.trim(),

      'status': 'scheduled',

      'send_email': true,

    });

    if (res is Map && res.containsKey('id')) {

      final tc = TeleConsultation.fromJson(Map<String, dynamic>.from(res));

      final idx = _cachedAppointments.indexWhere((c) => c.id == id);

      if (idx != -1) {

        _cachedAppointments[idx] = tc;

      } else {

        _cachedAppointments.insert(0, tc);

      }

      _appointmentsCtrl.add(_cachedAppointments);

      return tc;

    }

    throw Exception('Failed to schedule tele-consultation.');

  }



  static Future<TeleConsultation> bookConsultation({

    required String beneficiaryId,

    required String doctorId,

    required String appointmentDate,

    required String slotTime,

    String? reason,

  }) async {

    final res = await Api.post('/tele_consultations', {

      'beneficiary_id': beneficiaryId,

      'doctor_id': doctorId,

      'appointment_date': appointmentDate,

      'slot_time': slotTime,

      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),

    });

    if (res is Map) {

      if (res['error'] == 'SLOT_ALREADY_BOOKED') {

        throw Exception('This time slot is already booked. Please choose another available slot.');

      }

      final tc = TeleConsultation.fromJson(Map<String, dynamic>.from(res));

      _cachedAppointments.insert(0, tc);

      _appointmentsCtrl.add(_cachedAppointments);

      return tc;

    }

    throw Exception('Failed to book teleconsultation.');

  }



  static Future<List<TeleConsultation>> fetchAppointments({

    String? doctorId,

    String? beneficiaryId,

    String? status,

  }) async {

    try {

      final queryParams = <String>[];

      if (doctorId != null && doctorId.isNotEmpty) queryParams.add('doctor_id=$doctorId');

      if (beneficiaryId != null && beneficiaryId.isNotEmpty) queryParams.add('beneficiary_id=$beneficiaryId');

      if (status != null && status.isNotEmpty) queryParams.add('status=$status');



      final url = '/tele_consultations' + (queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '');

      final res = await Api.get(url);

      if (res is List) {

        final list = res.map((j) => TeleConsultation.fromJson(Map<String, dynamic>.from(j as Map))).toList();

        _cachedAppointments = list;

        _appointmentsCtrl.add(_cachedAppointments);

        return list;

      }

    } catch (_) {}

    return [];

  }



  static Future<TeleConsultation?> getConsultationById(String id) async {

    final cleanId = id.trim();

    if (cleanId.isEmpty) return null;

    // 1. Check local cache first

    for (final tc in _cachedAppointments) {

      if (tc.id == cleanId || tc.appointmentNumber == cleanId) {

        return tc;

      }

    }

    // 2. Fetch fresh appointments and search

    try {

      final list = await fetchAppointments();

      for (final tc in list) {

        if (tc.id == cleanId || tc.appointmentNumber == cleanId) {

          return tc;

        }

      }

    } catch (_) {}

    return null;

  }



  static Future<void> updateConsultation(String id, {String? status, String? prescription, String? doctorNotes}) async {

    try {

      await Api.patch('/tele_consultations?id=$id', {

        if (status != null) 'status': status,

        if (prescription != null) 'prescription': prescription,

        if (doctorNotes != null) 'doctor_notes': doctorNotes,

      });

      final idx = _cachedAppointments.indexWhere((c) => c.id == id);

      if (idx != -1) {

        final cur = _cachedAppointments[idx];

        _cachedAppointments[idx] = TeleConsultation(

          id: cur.id,

          appointmentNumber: cur.appointmentNumber,

          beneficiaryId: cur.beneficiaryId,

          beneficiaryName: cur.beneficiaryName,

          beneficiaryPhone: cur.beneficiaryPhone,

          beneficiaryEmail: cur.beneficiaryEmail,

          beneficiaryPhoto: cur.beneficiaryPhoto,

          beneficiaryAge: cur.beneficiaryAge,

          beneficiaryBloodGroup: cur.beneficiaryBloodGroup,

          beneficiaryConditions: cur.beneficiaryConditions,

          doctorId: cur.doctorId,

          doctorName: cur.doctorName,

          doctorPhone: cur.doctorPhone,

          doctorEmail: cur.doctorEmail,

          doctorPhoto: cur.doctorPhoto,

          doctorSpecialty: cur.doctorSpecialty,

          hospitalName: cur.hospitalName,

          appointmentDate: cur.appointmentDate,

          slotTime: cur.slotTime,

          durationMinutes: cur.durationMinutes,

          meetLink: cur.meetLink,

          reason: cur.reason,

          prescription: prescription ?? cur.prescription,

          doctorNotes: doctorNotes ?? cur.doctorNotes,

          status: status ?? cur.status,

          createdAt: cur.createdAt,

        );

        _appointmentsCtrl.add(_cachedAppointments);

      }

    } catch (_) {}

  }

}







