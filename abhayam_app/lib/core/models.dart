import 'dart:convert';

DateTime _parseDate(dynamic val) {
  if (val == null) return DateTime.now();
  try {
    String str = val.toString().replaceAll(' ', 'T');
    if (!str.endsWith('Z') && !str.contains('+') && !str.contains('-', 10)) {
      str += 'Z';
    }
    return DateTime.parse(str).toLocal();
  } catch (_) {
    return DateTime.now();
  }
}

class Hospital {
  final String id, name;
  final String? address, area, phone;
  final bool isActive;
  Hospital({required this.id, required this.name, this.address, this.area, this.phone, this.isActive = true});
  factory Hospital.fromJson(Map<String, dynamic> j) => Hospital(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        address: j['address']?.toString(),
        area: j['area']?.toString(),
        phone: j['phone']?.toString(),
        isActive: j['is_active'] == null ? true : (j['is_active'] == 1 || j['is_active'] == true || j['is_active'] == '1' || j['is_active'] == 'true'),
      );
}

class Profile {
  final String id, role, fullName;
  final String? phone, email, address, volunteerType, photoUrl, hospitalId, hospitalName, specialty, qualification;
  final bool isActive;
  Profile({
    required this.id,
    required this.role,
    required this.fullName,
    this.phone,
    this.email,
    this.address,
    this.volunteerType,
    this.photoUrl,
    this.hospitalId,
    this.hospitalName,
    this.specialty,
    this.qualification,
    this.isActive = true,
  });
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: (j['id'] ?? '').toString(),
        role: j['role'] ?? 'beneficiary',
        fullName: j['full_name'] ?? '',
        phone: j['phone'],
        email: j['email'],
        address: j['address'],
        volunteerType: j['volunteer_type'],
        photoUrl: j['photo_url'] ?? j['avatar_url'],
        hospitalId: j['hospital_id'] ?? j['preferred_hospital_id'],
        hospitalName: j['hospital_name'] ?? j['regular_hospital'],
        specialty: j['specialty'],
        qualification: j['qualification'],
        isActive: j['is_active'] == null ? true : (j['is_active'] == 1 || j['is_active'] == true || j['is_active'] == '1' || j['is_active'] == 'true'),
      );
  String get name => fullName;

  bool get isDualRole =>
      role == 'field_executive_volunteer' ||
      role == 'both' ||
      volunteerType == 'both' ||
      (role == 'field_executive' && volunteerType == 'volunteer') ||
      (role == 'volunteer' && volunteerType == 'field_executive');

  bool get isFieldExec =>
      role == 'field_executive' ||
      role == 'field_exec' ||
      role.toLowerCase().contains('exec') ||
      role.toLowerCase().contains('field') ||
      volunteerType == 'salaried' ||
      isDualRole;

  bool get isVolunteer =>
      role == 'volunteer' ||
      isDualRole;

  List<String> get hospitalIds => (hospitalId ?? '')
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty && s.toLowerCase() != 'unassigned')
      .toList();

  List<String> get hospitalNames => (hospitalName ?? '')
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty && s.toLowerCase() != 'unassigned')
      .toList();

  bool coversHospital(String? targetHospId, [String? targetHospName]) {
    if (hospitalId == null || hospitalId!.isEmpty) return false;
    final ids = hospitalIds;
    if (targetHospId != null && ids.contains(targetHospId.trim())) return true;
    if (targetHospName != null && targetHospName.isNotEmpty) {
      final names = (hospitalName ?? '').toLowerCase();
      if (names.contains(targetHospName.toLowerCase().trim())) return true;
    }
    return false;
  }
}

class Beneficiary {
  final String id;
  final String? code, sex, bloodGroup, familyDoctorName, familyDoctorPhone,
      regularHospital, preferredHospitalId, membershipStatus;
  final int? age;
  final List<String> existingDiseases;
  Beneficiary({required this.id, this.code, this.sex, this.bloodGroup,
      this.familyDoctorName, this.familyDoctorPhone, this.regularHospital,
      this.preferredHospitalId, this.membershipStatus, this.age,
      this.existingDiseases = const []});
  factory Beneficiary.fromJson(Map<String, dynamic> j) {
    dynamic diseasesRaw = j['existing_diseases'];
    List<String> diseases = [];
    if (diseasesRaw is String && diseasesRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(diseasesRaw);
        if (decoded is List) {
          diseases = List<String>.from(decoded);
        }
      } catch (_) {}
    } else if (diseasesRaw is List) {
      diseases = List<String>.from(diseasesRaw);
    }
    return Beneficiary(
      id: j['id'],
      code: j['beneficiary_code'],
      age: j['age'],
      sex: j['sex'],
      bloodGroup: j['blood_group'],
      familyDoctorName: j['family_doctor_name'],
      familyDoctorPhone: j['family_doctor_phone'],
      regularHospital: j['regular_hospital'],
      preferredHospitalId: j['preferred_hospital_id'],
      membershipStatus: j['membership_status'],
      existingDiseases: diseases,
    );
  }
}

class SosCase {
  final String id, beneficiaryId, status;
  final String? caseNumber, hospitalId, assignedVolunteerId, notes;
  final DateTime triggeredAt;
  final Map<String, dynamic> raw;
  SosCase({required this.id, required this.beneficiaryId, required this.status,
      this.caseNumber, this.hospitalId, this.assignedVolunteerId, this.notes,
      required this.triggeredAt, this.raw = const {}});
  // Remembers each case's time so repeated stream parses don't drift to "now".
  static final Map<String, DateTime> _timeCache = {};

  DateTime? get appointmentAt {
    final value = raw['appointment_at']?.toString();
    return value == null ? null : DateTime.tryParse(value)?.toLocal();
  }

  bool hasAppointmentOn(DateTime day) {
    final appointment = appointmentAt;
    final localDay = day.toLocal();
    return appointment != null && appointment.year == localDay.year &&
        appointment.month == localDay.month && appointment.day == localDay.day;
  }

  /// Current assignment takes precedence over a legacy pending status. Timeline
  /// entries describe past events and must not override this current state.
  String get currentStatus {
    final current = status.toLowerCase().trim();
    final staffId = (assignedVolunteerId ?? '').trim().toLowerCase();
    if (['triggered', 'pending', 'new'].contains(current) &&
        !['', 'none', 'null', 'unassigned'].contains(staffId)) {
      return 'volunteer_assigned';
    }
    return current;
  }

  factory SosCase.fromJson(Map<String, dynamic> j) {
    final rawId = (j['id'] ?? 'req_${DateTime.now().millisecondsSinceEpoch}').toString();
    final rawT = j['triggered_at'] ?? j['created_at'];
    DateTime parsedDate;
    if (rawT != null) {
      parsedDate = _parseDate(rawT);
      _timeCache[rawId] = parsedDate; // real DB time — remember it
    } else {
      parsedDate = _timeCache[rawId] ??= DateTime.now(); // stable fallback
    }
    return SosCase(
      id: rawId,
      beneficiaryId: (j['beneficiary_id'] ?? '').toString(),
      status: (j['status'] ?? 'triggered').toString(),
      caseNumber: j['case_number']?.toString(),
      hospitalId: j['hospital_id']?.toString(),
      assignedVolunteerId: j['assigned_volunteer_id']?.toString(),
      notes: j['notes']?.toString(),
      triggeredAt: parsedDate,
      raw: j,
    );
  }

  SosCase copyWith({
    String? id,
    String? beneficiaryId,
    String? status,
    String? caseNumber,
    String? hospitalId,
    String? assignedVolunteerId,
    String? notes,
    DateTime? triggeredAt,
    Map<String, dynamic>? raw,
  }) {
    return SosCase(
      id: id ?? this.id,
      beneficiaryId: beneficiaryId ?? this.beneficiaryId,
      status: status ?? this.status,
      caseNumber: caseNumber ?? this.caseNumber,
      hospitalId: hospitalId ?? this.hospitalId,
      assignedVolunteerId: assignedVolunteerId ?? this.assignedVolunteerId,
      notes: notes ?? this.notes,
      triggeredAt: triggeredAt ?? this.triggeredAt,
      raw: raw ?? this.raw,
    );
  }

  String get serviceType {
    final rawSt = raw['service_type']?.toString().toLowerCase().trim() ?? '';
    final n = (notes ?? '').toLowerCase();

    // 1. Explicit OP (Outpatient) Hospital Consultation - checked FIRST!
    if (rawSt.contains('op') ||
        rawSt.contains('outpatient') ||
        n.contains('service: op') ||
        n.contains('[op service]') ||
        n.contains('op service') ||
        n.contains('service: outpatient') ||
        n.contains('outpatient') ||
        n.contains('routine doctor visit') ||
        n.contains('hospital checkup') ||
        n.contains('specialist consultation') ||
        n.contains('diagnostic scan') ||
        n.contains('physiotherapy')) {
      return 'OP Service';
    }

    // 2. Explicit IP (Inpatient) Hospital Admission
    if (rawSt.contains('ip') ||
        rawSt.contains('inpatient') ||
        rawSt.contains('admission') ||
        n.contains('service: ip') ||
        n.contains('[ip service]') ||
        n.contains('ip service') ||
        n.contains('service: inpatient') ||
        n.contains('inpatient') ||
        n.contains('surgery admission') ||
        n.contains('hospital stay') ||
        n.contains('critical care') ||
        n.contains('emergency admission')) {
      return 'IP Service';
    }

    // 3. Tele / Video / Online Consultation (Only when explicitly tele or online)
    if (rawSt.contains('tele') ||
        rawSt.contains('video') ||
        rawSt.contains('online') ||
        n.contains('service: tele') ||
        n.contains('tele consultation') ||
        n.contains('teleconsultation') ||
        n.contains('telecom') ||
        n.contains('doctor tele') ||
        n.contains('video consultation') ||
        n.contains('telemedicine') ||
        n.contains('tele doctor')) {
      return 'Tele Consultation';
    }

    // 4. Others (Elder Care / Home Attendant / Delivery)
    if (rawSt.contains('other') ||
        rawSt.contains('elder') ||
        rawSt.contains('custom') ||
        n.contains('service: other') ||
        n.contains('service: others') ||
        n.contains('[others]') ||
        n.contains('other service') ||
        n.contains('elder care') ||
        n.contains('medicine home delivery') ||
        n.contains('home nurse') ||
        n.contains('caregiver') ||
        n.contains('wheelchair') ||
        n.contains('hospital transport') ||
        n.contains('home attendant')) {
      return 'Others';
    }

    if (raw['service_type'] != null && raw['service_type'].toString().isNotEmpty) {
      return raw['service_type'].toString();
    }

    return 'Emergency';
  }

  bool get isTele {
    if (serviceType == 'OP Service' || serviceType == 'IP Service' || serviceType == 'Emergency' || serviceType == 'Others') {
      return false;
    }
    return serviceType == 'Tele Consultation';
  }

  bool get isOther {
    final st = serviceType.toLowerCase();
    if (st.contains('other')) return true;
    if (serviceType == 'OP Service' || serviceType == 'IP Service' || serviceType == 'Emergency' || serviceType == 'Tele Consultation') {
      return false;
    }
    return true;
  }

  bool get isOP => serviceType == 'OP Service';
  bool get isIP => serviceType == 'IP Service';
  bool get isEmergency => serviceType == 'Emergency';
  bool get isAssignableCase => !isTele && !isOther;
  bool get isCancelled => status.toLowerCase() == 'cancelled' || status.toLowerCase() == 'dropped';
  String? get cancelReason => raw['cancel_reason']?.toString() ?? raw['cancelReason']?.toString();
  String? get assignedStaffName {
    final sn = raw['assigned_staff_name']?.toString() ??
        raw['assigned_exec_name']?.toString() ??
        raw['volunteer_name']?.toString();
    if (sn != null && sn.trim().isNotEmpty) return sn.trim();
    final n = notes ?? '';
    if (n.contains('Assigned to ')) {
      final match = RegExp(r'Assigned to\s+([^(·\n|]+)').firstMatch(n);
      if (match != null && match.group(1) != null) {
        final ext = match.group(1)!.trim();
        if (ext.isNotEmpty) return ext;
      }
    }
    return null;
  }

  String? get assignedStaffPhone {
    final sp = raw['assigned_staff_phone']?.toString() ??
        raw['volunteer_phone']?.toString();
    if (sp != null && sp.trim().isNotEmpty) return sp.trim();
    final n = notes ?? '';
    if (n.contains('(Ph:')) {
      final match = RegExp(r'\(Ph:\s*([0-9+ ]+)\)').firstMatch(n);
      if (match != null && match.group(1) != null) {
        final ext = match.group(1)!.trim();
        if (ext.isNotEmpty) return ext;
      }
    }
    return null;
  }


  /// Returns clean notes with all metadata tags (⟦BEN|...⟧, ⟦CREATOR|...⟧, etc.) stripped
  String get cleanNotes {
    var n = (notes ?? '').toString();
    n = n.replaceAll(RegExp(r'⟦BEN\|[^⟧]*⟧'), '');
    n = n.replaceAll(RegExp(r'⟦CREATOR\|[^⟧]*⟧'), '');
    n = n.replaceAll(RegExp(r'⟦[^⟧]*⟧'), '');
    n = n.trim().replaceAll(RegExp(r'[,|]\s*$'), '').trim();
    if (n.startsWith('Service:') && n.contains('|')) {
      final parts = n.split('|');
      if (parts.length > 1) {
        n = parts.sublist(1).join(' | ').trim();
      }
    }
    return n;
  }

  String get serviceProblem {
    var rawNotes = (notes ?? '').toString().split('⟦BEN|')[0];
    rawNotes = rawNotes.split('⟦CREATOR|')[0];
    if (rawNotes.contains('Doctor Consult:')) {
      return rawNotes.split('Doctor Consult:')[1].trim();
    } else if (rawNotes.contains('Problem:')) {
      return rawNotes.split('Problem:')[1].trim();
    } else if (rawNotes.contains('Details:')) {
      return rawNotes.split('Details:')[1].trim();
    } else if (rawNotes.contains('Reason:')) {
      return rawNotes.split('Reason:')[1].trim();
    } else if (rawNotes.contains('Requirement:')) {
      return rawNotes.split('Requirement:')[1].trim();
    } else if (rawNotes.contains('|')) {
      final parts = rawNotes.split('|');
      if (parts.length > 2) return parts.sublist(2).join(' | ').trim();
      if (parts.length > 1) return parts[1].trim();
    }
    return rawNotes.isNotEmpty ? rawNotes : 'General Service Request';
  }

  String get displayCaseNumber {
    final cn = caseNumber ?? '';
    if (cn.isNotEmpty) return cn.replaceAll('SOS-', 'REQ-').replaceAll('SOS', 'REQ');
    final safeId = id.length >= 6 ? id.substring(0, 6) : id;
    return 'REQ-${safeId.toUpperCase()}';
  }

  String get patientName {
    final n = (raw['patient_name'] ?? raw['patientName'] ?? raw['beneficiary_name'] ?? '').toString();
    if (n.isNotEmpty) return n;
    final b = raw['beneficiaries'];
    if (b is Map) {
      final p = b['profiles'];
      if (p is Map && p['full_name'] != null) return p['full_name'].toString();
    }
    return '';
  }

  String get beneficiaryName {
    final pn = patientName;
    if (pn.isNotEmpty && pn != 'Beneficiary') return pn;
    final n = notes ?? '';
    if (n.contains('⟦BEN|')) {
      final parts = n.split('⟦BEN|')[1].split('⟧')[0].split('|');
      if (parts.isNotEmpty && parts[0].isNotEmpty) return parts[0];
    }
    if (raw['beneficiary_name'] != null && raw['beneficiary_name'].toString().isNotEmpty) {
      return raw['beneficiary_name'].toString();
    }
    if (raw['full_name'] != null && raw['full_name'].toString().isNotEmpty) {
      return raw['full_name'].toString();
    }
    return pn.isNotEmpty ? pn : 'Beneficiary Member';
  }

  String get beneficiaryCode {
    final code = (raw['beneficiary_code'] ?? raw['code'] ?? '').toString().trim();
    if (code.isNotEmpty && code != '—' && code != 'null') {
      if (!code.toUpperCase().contains(RegExp(r'BEN-[0-9A-F]{20,}'))) {
        return code;
      }
    }
    final n = notes ?? '';
    if (n.contains('⟦BEN|')) {
      final parts = n.split('⟦BEN|')[1].split('⟧')[0].split('|');
      if (parts.length > 1 && parts[1].trim().toUpperCase().startsWith('BEN-')) {
        final cand = parts[1].trim();
        if (!cand.toUpperCase().contains(RegExp(r'BEN-[0-9A-F]{20,}'))) {
          return cand;
        }
      }
    }
    if (beneficiaryId.toUpperCase().startsWith('BEN-') && !beneficiaryId.toUpperCase().contains(RegExp(r'BEN-[0-9A-F]{20,}'))) {
      return beneficiaryId;
    }
    return '';
  }

  String get beneficiaryPhone {
    final n = notes ?? '';
    if (n.contains('⟦BEN|')) {
      final parts = n.split('⟦BEN|')[1].split('⟧')[0].split('|');
      if (parts.length > 1 && parts[1].isNotEmpty) {
        final p = parts[1].trim();
        final cleanDigits = p.replaceAll(RegExp(r'\D'), '');
        if (!p.toUpperCase().startsWith('BEN-') && cleanDigits.length >= 10) return p;
      }
    }
    if (raw['beneficiary_phone'] != null && raw['beneficiary_phone'].toString().isNotEmpty) {
      final p = raw['beneficiary_phone'].toString().trim();
      final cleanDigits = p.replaceAll(RegExp(r'\D'), '');
      if (!p.toUpperCase().startsWith('BEN-') && cleanDigits.length >= 10) return p;
    }
    if (raw['phone'] != null && raw['phone'].toString().isNotEmpty) {
      final p = raw['phone'].toString().trim();
      final cleanDigits = p.replaceAll(RegExp(r'\D'), '');
      if (!p.toUpperCase().startsWith('BEN-') && cleanDigits.length >= 10) return p;
    }
    final cleanId = beneficiaryId.replaceAll(RegExp(r'\D'), '');
    if (cleanId.length == 10) return cleanId;
    return '';
  }

  String get beneficiaryPhotoUrl {
    final n = notes ?? '';
    if (n.contains('⟦BEN|')) {
      final parts = n.split('⟦BEN|')[1].split('⟧')[0].split('|');
      if (parts.length > 2 && parts[2].isNotEmpty) return parts[2];
    }
    return (raw['beneficiary_photo_url'] ?? raw['photo_url'] ?? '').toString();
  }

  String? get hospitalName {
    final hn = (raw['hospital_name'] ?? raw['hospitalName'])?.toString();
    if (hn != null && hn.isNotEmpty) return hn;
    final h = raw['hospitals'];
    if (h is Map && h['name'] != null) return h['name'].toString();
    final n = notes ?? '';
    if (n.contains('Hospital:')) {
      final ext = n.split('Hospital:')[1].split('|')[0].split('⟦')[0].trim();
      if (ext.isNotEmpty) return ext;
    }
    return null;
  }

  /// Name of staff/FE who created the request or enrolled the beneficiary
  String? get createdByName {
    final rawName = raw['created_by_name']?.toString() ?? raw['field_registered_by_name']?.toString();
    if (rawName != null && rawName.trim().isNotEmpty) return rawName.trim();
    final n = notes ?? '';
    if (n.contains('⟦CREATOR|')) {
      final parts = n.split('⟦CREATOR|')[1].split('⟧')[0].split('|');
      if (parts.length > 1 && parts[1].trim().isNotEmpty) return parts[1].trim();
    }
    return null;
  }

  /// Phone of staff/FE who created the request or enrolled the beneficiary
  String? get createdByPhone {
    final rawPhone = raw['created_by_phone']?.toString() ?? raw['field_registered_by_phone']?.toString();
    if (rawPhone != null && rawPhone.trim().isNotEmpty) return rawPhone.trim();
    final n = notes ?? '';
    if (n.contains('⟦CREATOR|')) {
      final parts = n.split('⟦CREATOR|')[1].split('⟧')[0].split('|');
      if (parts.length > 2 && parts[2].trim().isNotEmpty) return parts[2].trim();
    }
    return null;
  }

  /// Role of staff who created the request
  String? get createdByRole {
    final rawRole = raw['created_by_role']?.toString() ?? raw['field_registered_by_role']?.toString();
    if (rawRole != null && rawRole.trim().isNotEmpty) return rawRole.trim();
    final n = notes ?? '';
    if (n.contains('⟦CREATOR|')) {
      final parts = n.split('⟦CREATOR|')[1].split('⟧')[0].split('|');
      if (parts.length > 3 && parts[3].trim().isNotEmpty) return parts[3].trim();
    }
    return null;
  }

  /// Whether the request was created by a Field Executive (or beneficiary registered by FE)
  bool get isCreatedByFieldExec {
    final rawIsField = raw['is_created_by_field_exec'];
    if (rawIsField == true || rawIsField == 1 || rawIsField == '1' || rawIsField == 'true') {
      return true;
    }
    final r = (createdByRole ?? '').toLowerCase();
    if (r.contains('field') || r == 'both' || r.contains('salaried')) return true;
    final n = notes ?? '';
    if (n.contains('⟦CREATOR|')) {
      final parts = n.split('⟦CREATOR|')[1].split('⟧')[0].split('|');
      if (parts.length > 3) {
        final rolePart = parts[3].trim().toLowerCase();
        if (rolePart.contains('field') || rolePart == 'both' || rolePart.contains('salaried')) return true;
      }
    }
    final fbrName = raw['field_registered_by_name']?.toString() ?? '';
    if (fbrName.trim().isNotEmpty) return true;
    return false;
  }
}

class CaseUpdate {
  final String id, caseId, status;
  final String? note;
  final DateTime createdAt;
  CaseUpdate({required this.id, required this.caseId, required this.status,
      this.note, required this.createdAt});
  factory CaseUpdate.fromJson(Map<String, dynamic> j) {
    final parsedDate = _parseDate(j['created_at']);
    return CaseUpdate(
      id: (j['id'] ?? '').toString(),
      caseId: (j['case_id'] ?? '').toString(),
      status: (j['status'] ?? 'triggered').toString(),
      note: j['note']?.toString(),
      createdAt: parsedDate,
    );
  }
}

class AppNotification {
  final String id, title;
  final String? body, caseId;
  final bool isRead;
  final DateTime createdAt;
  AppNotification({required this.id, required this.title, this.body,
      this.caseId, required this.isRead, required this.createdAt});
  factory AppNotification.fromJson(Map<String, dynamic> j) {
    final parsedDate = _parseDate(j['created_at']);
    final rawRead = j['is_read'];
    final parsedIsRead = rawRead == true || rawRead == 1 || rawRead == '1' || rawRead == 'true';
    return AppNotification(
      id: (j['id'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      body: j['body']?.toString(),
      caseId: j['case_id']?.toString(),
      isRead: parsedIsRead,
      createdAt: parsedDate,
    );
  }
}

const Map<String, String> caseStatusLabels = {
  'triggered': 'Request Sent',
  'secretary_notified': 'Coordinator Notified',
  'volunteer_assigned': 'Field Executive Assigned',
  'ambulance_dispatched': 'Request Accepted',
  'reached_hospital': 'Reached Hospital',
  'received_by_volunteer': 'Beneficiary Received',
  'under_treatment': 'Under Treatment',
  'in_progress': 'In Progress',
  'ongoing': 'In Progress',
  'discharged': 'Discharged',
  'closed': 'Case Closed',
  'resolved': 'Resolved & Completed',
  'completed': 'Resolved & Completed',
  'scheduled': 'Doctor Consultation Scheduled',
  'assigned': 'Doctor Consultation Scheduled',
  'cancelled': 'Cancelled / Dropped',
  'dropped': 'Dropped',
  'reopened': 'Request Reopened',
};

const List<String> commonDiseases = [
  'Diabetes', 'High Blood Pressure', 'Heart Disease', 'Asthma',
  'Arthritis', 'Kidney Disease', 'Thyroid', 'Cancer', 'Dementia', 'Stroke history',
];

class DoctorProfile {
  final String id;
  final String fullName;
  final String phone;
  final String? email;
  final String? photoUrl;
  final String specialty;
  final String qualification;
  final String hospitalName;
  final bool isActive;
  final String? password;

  DoctorProfile({
    required this.id,
    required this.fullName,
    required this.phone,
    this.email,
    this.photoUrl,
    required this.specialty,
    required this.qualification,
    required this.hospitalName,
    this.isActive = true,
    this.password,
  });

  factory DoctorProfile.fromJson(Map<String, dynamic> j) {
    return DoctorProfile(
      id: (j['id'] ?? '').toString(),
      fullName: (j['full_name'] ?? '').toString(),
      phone: (j['phone'] ?? '').toString(),
      email: j['email']?.toString(),
      photoUrl: j['photo_url']?.toString(),
      specialty: (j['specialty'] ?? 'Consultant Physician').toString(),
      qualification: (j['qualification'] ?? 'MBBS').toString(),
      hospitalName: (j['hospital_name'] ?? 'Abhayam Healthcare').toString(),
      isActive: j['is_active'] != false && j['is_active'] != 0 && j['is_active'] != '0',
      password: j['password']?.toString(),
    );
  }
}

class TeleConsultation {
  final String id;
  final String appointmentNumber;
  final String beneficiaryId;
  final String beneficiaryName;
  final String beneficiaryPhone;
  final String? beneficiaryEmail;
  final String? beneficiaryPhoto;
  final int? beneficiaryAge;
  final String? beneficiaryBloodGroup;
  final List<String> beneficiaryConditions;
  final String? preferredSlot;
  final String? doctorId;
  final String? doctorName;
  final String? doctorPhone;
  final String? doctorEmail;
  final String? doctorPhoto;
  final String? doctorSpecialty;
  final String? hospitalName;
  final String? appointmentDate;
  final String? slotTime;
  final int durationMinutes;
  final String meetLink;
  final String? reason;
  final String? prescription;
  final String? doctorNotes;
  final String? cancellationReason;
  final String status;
  final DateTime createdAt;

  TeleConsultation({
    required this.id,
    required this.appointmentNumber,
    required this.beneficiaryId,
    required this.beneficiaryName,
    required this.beneficiaryPhone,
    this.beneficiaryEmail,
    this.beneficiaryPhoto,
    this.beneficiaryAge,
    this.beneficiaryBloodGroup,
    this.beneficiaryConditions = const [],
    this.preferredSlot,
    this.doctorId,
    this.doctorName,
    this.doctorPhone,
    this.doctorEmail,
    this.doctorPhoto,
    this.doctorSpecialty,
    this.hospitalName,
    this.appointmentDate,
    this.slotTime,
    this.durationMinutes = 30,
    this.meetLink = '',
    this.reason,
    this.prescription,
    this.doctorNotes,
    this.cancellationReason,
    required this.status,
    required this.createdAt,
  });

  bool get isPending => status.toLowerCase() == 'pending';
  bool get isScheduled => status.toLowerCase() == 'scheduled';
  bool get isRescheduled => status.toLowerCase() == 'rescheduled';
  bool get isCompleted => status.toLowerCase() == 'completed';
  bool get isCancelled => status.toLowerCase() == 'cancelled';

  factory TeleConsultation.fromJson(Map<String, dynamic> j) {
    List<String> conditions = [];
    if (j['beneficiary_conditions'] is List) {
      conditions = (j['beneficiary_conditions'] as List).map((e) => e.toString()).toList();
    }
    return TeleConsultation(
      id: (j['id'] ?? '').toString(),
      appointmentNumber: (j['appointment_number'] ?? '').toString(),
      beneficiaryId: (j['beneficiary_id'] ?? '').toString(),
      beneficiaryName: (j['beneficiary_name'] ?? 'Beneficiary').toString(),
      beneficiaryPhone: (j['beneficiary_phone'] ?? '').toString(),
      beneficiaryEmail: j['beneficiary_email']?.toString(),
      beneficiaryPhoto: j['beneficiary_photo']?.toString(),
      beneficiaryAge: j['beneficiary_age'] is int ? j['beneficiary_age'] : int.tryParse(j['beneficiary_age']?.toString() ?? ''),
      beneficiaryBloodGroup: j['beneficiary_blood_group']?.toString(),
      beneficiaryConditions: conditions,
      preferredSlot: j['preferred_slot']?.toString(),
      doctorId: j['doctor_id']?.toString(),
      doctorName: j['doctor_name']?.toString(),
      doctorPhone: j['doctor_phone']?.toString(),
      doctorEmail: j['doctor_email']?.toString(),
      doctorPhoto: j['doctor_photo']?.toString(),
      doctorSpecialty: j['doctor_specialty']?.toString(),
      hospitalName: j['hospital_name']?.toString(),
      appointmentDate: j['appointment_date']?.toString(),
      slotTime: j['slot_time']?.toString(),
      durationMinutes: (j['duration_minutes'] is int) ? j['duration_minutes'] : (int.tryParse(j['duration_minutes']?.toString() ?? '30') ?? 30),
      meetLink: (j['meet_link'] ?? '').toString(),
      reason: j['reason']?.toString(),
      prescription: j['prescription']?.toString(),
      doctorNotes: j['doctor_notes']?.toString(),
      cancellationReason: j['cancellation_reason']?.toString(),
      status: (j['status'] ?? 'pending').toString(),
      createdAt: _parseDate(j['created_at']),
    );
  }
}

/// Volunteer working days and shift time slots schedule model
class VolunteerSchedule {
  static const List<String> standardDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> standardShifts = [
    '9 AM – 11 AM',
    '11 AM – 1 PM',
    '2 PM – 4 PM',
    '4 PM – 6 PM',
    '6 PM – 8 PM',
  ];

  final bool isDayWise;
  final List<String> days; // sorted list of active days
  final List<String> shifts; // uniform shifts if !isDayWise
  final Map<String, List<String>> dayShifts; // day -> shifts if isDayWise
  final bool isSalaried; // salaried Field Executive

  VolunteerSchedule({
    this.isDayWise = false,
    Iterable<String>? days,
    Iterable<String>? shifts,
    Map<String, Iterable<String>>? dayShifts,
    this.isSalaried = false,
  })  : days = sortDays(days ?? []),
        shifts = sortShifts(shifts ?? []),
        dayShifts = (dayShifts ?? {}).map((k, v) => MapEntry(k, sortShifts(v)));

  static List<String> sortDays(Iterable<String> inputDays) {
    final list = inputDays.map((d) => normalizeDay(d)).where((d) => d.isNotEmpty).toSet().toList();
    list.sort((a, b) {
      final idxA = standardDays.indexOf(a);
      final idxB = standardDays.indexOf(b);
      return (idxA == -1 ? 99 : idxA).compareTo(idxB == -1 ? 99 : idxB);
    });
    return list;
  }

  static List<String> sortShifts(Iterable<String> inputShifts) {
    final list = inputShifts.map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().toList();
    list.sort((a, b) {
      final idxA = standardShifts.indexWhere((s) => s.toLowerCase() == a.toLowerCase());
      final idxB = standardShifts.indexWhere((s) => s.toLowerCase() == b.toLowerCase());
      return (idxA == -1 ? 99 : idxA).compareTo(idxB == -1 ? 99 : idxB);
    });
    return list;
  }

  static String normalizeDay(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.startsWith('mon')) return 'Mon';
    if (clean.startsWith('tue')) return 'Tue';
    if (clean.startsWith('wed')) return 'Wed';
    if (clean.startsWith('thu')) return 'Thu';
    if (clean.startsWith('fri')) return 'Fri';
    if (clean.startsWith('sat')) return 'Sat';
    if (clean.startsWith('sun')) return 'Sun';
    return raw.trim();
  }

  factory VolunteerSchedule.parse(String? raw, {bool isSalaried = false}) {
    if (isSalaried) {
      return VolunteerSchedule(
        isDayWise: false,
        days: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
        shifts: ['8 AM – 8 PM'],
        isSalaried: true,
      );
    }
    if (raw == null || raw.trim().isEmpty) {
      return VolunteerSchedule(
        isDayWise: false,
        days: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
        shifts: ['9 AM – 11 AM', '2 PM – 4 PM'],
      );
    }

    final s = raw.trim();
    // Check if day-wise format e.g. "Mon: 2 PM – 4 PM; Wed: 9 AM – 11 AM, 11 AM – 1 PM"
    if (s.contains(';') || (s.contains(':') && !s.contains('|'))) {
      final entries = s.split(';');
      final Map<String, List<String>> map = {};
      final Set<String> daySet = {};

      for (final part in entries) {
        if (!part.contains(':')) continue;
        final sub = part.split(':');
        final d = normalizeDay(sub[0]);
        if (d.isNotEmpty) {
          daySet.add(d);
          final shiftList = sub[1]
              .split(',')
              .map((x) => x.trim())
              .where((x) => x.isNotEmpty)
              .toList();
          map[d] = shiftList;
        }
      }

      if (daySet.isNotEmpty) {
        return VolunteerSchedule(
          isDayWise: true,
          days: daySet.toList(),
          dayShifts: map,
        );
      }
    }

    // Uniform format e.g. "Mon, Tue, Thu | 9 AM – 11 AM, 2 PM – 4 PM" or "Mon, Tue, Wed"
    final parts = s.split('|');
    final rawDays = parts[0].split(',').map((x) => x.trim()).where((x) => x.isNotEmpty);
    final rawShifts = parts.length > 1
        ? parts[1].split(',').map((x) => x.trim()).where((x) => x.isNotEmpty)
        : <String>['9 AM – 11 AM', '2 PM – 4 PM'];

    return VolunteerSchedule(
      isDayWise: false,
      days: rawDays.toList(),
      shifts: rawShifts.toList(),
    );
  }

  String toFormattedString() {
    if (isDayWise) {
      final sortedD = sortDays(days);
      final list = <String>[];
      for (final d in sortedD) {
        final dShifts = sortShifts(dayShifts[d] ?? []);
        if (dShifts.isNotEmpty) {
          list.add('$d: ${dShifts.join(', ')}');
        } else {
          list.add('$d: All Day');
        }
      }
      return list.join('; ');
    } else {
      final dStr = sortDays(days).join(', ');
      final sStr = sortShifts(shifts).join(', ');
      if (sStr.isEmpty) return dStr;
      return '$dStr | $sStr';
    }
  }

  String get displayDays {
    if (days.isEmpty) return 'No Days Assigned';
    return sortDays(days).join(', ');
  }

  String get displaySummary {
    if (isSalaried) return '8 AM – 8 PM';
    if (isDayWise) {
      final sortedD = sortDays(days);
      final list = <String>[];
      for (final d in sortedD) {
        final dShifts = sortShifts(dayShifts[d] ?? []);
        list.add('$d: ${dShifts.isNotEmpty ? dShifts.join(', ') : "Any"}');
      }
      return list.join(' · ');
    } else {
      if (shifts.isEmpty) return 'Flexible Shifts';
      return sortShifts(shifts).join(', ');
    }
  }

  List<String> getShiftsForDay(String day) {
    final norm = normalizeDay(day);
    if (!days.contains(norm)) return [];
    if (isDayWise) {
      return dayShifts[norm] ?? [];
    }
    return shifts;
  }

  /// Checks whether volunteer is scheduled to be on duty at [targetTime]
  bool isAvailableAt([DateTime? targetTime]) {
    final target = targetTime ?? DateTime.now();
    // Weekday 1..7 -> Mon..Sun
    final dayStr = standardDays[target.weekday - 1];
    if (!days.contains(dayStr)) return false;

    if (isSalaried) {
      // Salaried staff: Mon–Sat 8 AM to 8 PM
      final hour = target.hour;
      return hour >= 8 && hour < 20;
    }

    final activeShifts = getShiftsForDay(dayStr);
    if (activeShifts.isEmpty) return true; // flexible all day

    final currentMins = target.hour * 60 + target.minute;

    for (final shift in activeShifts) {
      final s = shift.toLowerCase();
      // Match "9 AM – 11 AM" or "9:00 AM - 11:00 AM" or "2 PM - 4 PM"
      final interval = _parseShiftInterval(s);
      if (interval != null) {
        if (currentMins >= interval.$1 && currentMins <= interval.$2) {
          return true;
        }
      }
    }

    return false;
  }

  static (int, int)? _parseShiftInterval(String shiftStr) {
    final s = shiftStr.replaceAll('–', '-').replaceAll('—', '-');
    final parts = s.split('-');
    if (parts.length != 2) return null;

    final startMins = _parseTimeToMinutes(parts[0].trim());
    final endMins = _parseTimeToMinutes(parts[1].trim());
    if (startMins == null || endMins == null) return null;
    return (startMins, endMins);
  }

  static int? _parseTimeToMinutes(String timeStr) {
    final s = timeStr.trim().toLowerCase();
    final isPM = s.contains('pm');
    final isAM = s.contains('am');
    final clean = s.replaceAll('am', '').replaceAll('pm', '').trim();
    final parts = clean.split(':');
    final h = int.tryParse(parts[0].trim());
    if (h == null) return null;
    final m = parts.length > 1 ? (int.tryParse(parts[1].trim()) ?? 0) : 0;

    var hour24 = h;
    if (isPM && h < 12) hour24 += 12;
    if (isAM && h == 12) hour24 = 0;

    return hour24 * 60 + m;
  }
}
