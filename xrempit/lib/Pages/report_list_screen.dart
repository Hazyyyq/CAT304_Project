import "package:flutter/material.dart";
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../Components/report_block.dart';
import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';

class ReportListScreen extends StatefulWidget {
  const ReportListScreen({super.key});

  @override
  State<ReportListScreen> createState() => _ReportListScreenState();
}

class _ReportListScreenState extends State<ReportListScreen> {
  final reportsRef = firestoreDb.collection('reports');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Report List'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: reportsRef.orderBy('Time', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text('No reports found.'));
          }

          // Convert Firestore docs to a list
          final reports = snapshot.data!.docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>? ?? {};
            final rawTime = data['Time'];
            final DateTime timestamp = rawTime is Timestamp
                ? rawTime.toDate()
                : DateTime.now();
            return {
              'ID': data['ID']?.toString() ?? doc.id,
              'reportId': doc.id,
              'type': data['Type']?.toString() ?? '',
              'description': data['Details']?.toString() ?? '',
              'timestamp': timestamp,
              'status': data['Status']?.toString() ?? 'Pending',
              'location': data['Location']?.toString() ?? '',
            };
          }).toList();

          // Sort: SOS Pending first, then Pending, then Solved (newest first per tier)
          reports.sort((a, b) {
            final rankA = reportPriorityRank(
              a['status'] as String,
              a['type'] as String,
            );
            final rankB = reportPriorityRank(
              b['status'] as String,
              b['type'] as String,
            );
            if (rankA != rankB) return rankA.compareTo(rankB);
            return (b['timestamp'] as DateTime)
                .compareTo(a['timestamp'] as DateTime);
          });

          return RefreshIndicator(
            onRefresh: () async {
              // Trigger a rebuild (StreamBuilder auto updates)
              setState(() {});
            },
            child: ListView.builder(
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
                );
              },
            ),
          );
        },
      ),
    );
  }
}