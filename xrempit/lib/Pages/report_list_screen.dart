import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../Components/report_block.dart';
import '../Models/police_case_status.dart';
import '../Services/firestore_service.dart';
import '../Theme/app_theme.dart';

class ReportListScreen extends StatefulWidget {
  const ReportListScreen({super.key});

  @override
  State<ReportListScreen> createState() => _ReportListScreenState();
}

class _ReportListScreenState extends State<ReportListScreen> {
  final reportsRef = firestoreDb.collection('reports');

  @override
  Widget build(BuildContext context) {
    final statusColors = XRempitStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Reports'),
        actions: const [
          ThemeToggleButton(color: Color(0xFFF8FAFC)),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: StreamBuilder<QuerySnapshot>(
            stream: reportsRef.orderBy('Time', descending: true).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 48,
                          color: statusColors.mutedText,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No reports yet',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Submitted incidents will appear here in real time.',
                          style: TextStyle(color: statusColors.mutedText),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              }

              final reports = snapshot.data!.docs.map((doc) {
                final data = doc.data() as Map<String, dynamic>? ?? {};
                final rawTime = data['Time'];
                final DateTime timestamp =
                    rawTime is Timestamp ? rawTime.toDate() : DateTime.now();
                return {
                  'ID': data['ID']?.toString() ?? doc.id,
                  'reportId': doc.id,
                  'type': data['Type']?.toString() ?? '',
                  'description': data['Details']?.toString() ?? '',
                  'timestamp': timestamp,
                  'status': data['Status']?.toString() ?? 'Pending',
                  'location': data['Location']?.toString() ?? '',
                  'lastActionSummary':
                      data['lastActionSummary']?.toString() ?? '',
                };
              }).toList();

              reports.sort((a, b) {
                final rankA = policePriorityRank(
                  a['status'] as String,
                  a['type'] as String,
                );
                final rankB = policePriorityRank(
                  b['status'] as String,
                  b['type'] as String,
                );
                if (rankA != rankB) return rankA.compareTo(rankB);
                return (b['timestamp'] as DateTime)
                    .compareTo(a['timestamp'] as DateTime);
              });

              return RefreshIndicator(
                onRefresh: () async {
                  setState(() {});
                },
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: reports.length,
                  itemBuilder: (context, index) {
                    final report = reports[index];
                    final timestamp = report['timestamp'] as DateTime;
                    return ReportBlock(
                      reportId: report['ID'] as String,
                      title: report['type'] as String,
                      description: report['description'] as String,
                      date: DateFormat('yyyy-MM-dd').format(timestamp),
                      time: DateFormat('HH:mm:ss').format(timestamp),
                      status: report['status'] as String,
                      location: report['location'] as String,
                      type: report['type'] as String,
                      lastActionSummary: report['lastActionSummary'] as String,
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
