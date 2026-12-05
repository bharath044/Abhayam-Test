import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abhayam_app/core/models.dart';
import 'package:abhayam_app/screens/secretary/coordinator_teleconsult_tab.dart';

void main() {
  testWidgets('Test scheduled teleconsultation modal buttons', (tester) async {
    final tc = TeleConsultation(
      id: 'tc_1788448226_587',
      appointmentNumber: 'TC-2026-8419',
      beneficiaryId: 'user_1788447961',
      beneficiaryName: 'Gopi',
      beneficiaryPhone: '8484848484',
      beneficiaryEmail: 'shyamala7680@gmail.com',
      doctorId: 'doc_9494949494',
      doctorName: 'Bharath',
      doctorPhone: '9494949494',
      doctorEmail: 'bharathkaleeswaran004@gmail.com',
      hospitalName: 'PSG Hospitals',
      appointmentDate: '2026-09-03',
      slotTime: '06:00 PM - 06:30 PM',
      durationMinutes: 30,
      meetLink: 'https://meet.google.com/abh-1ac0-1cd',
      reason: 'Sugar',
      status: 'scheduled',
      createdAt: DateTime.now(),
      beneficiaryAge: 88,
      beneficiaryBloodGroup: 'B-',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return ElevatedButton(
                onPressed: () {
                  // Call modal
                },
                child: const Text('Open'),
              );
            },
          ),
        ),
      ),
    );
  });
}
