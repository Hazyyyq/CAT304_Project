//import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
//import 'dart:js' as js;

import '../Services/fetch_report_service.dart';
import '../Services/firestore_service.dart';

class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  final reportsRef = firestoreDb.collection('reports');
  final commentsRef = firestoreDb.collection('comments_reports');

  Future<void> openMap(GeoPoint point) async {
    final url =
        'https://www.google.com/maps/search/?api=1&query=${point.latitude},${point.longitude}';
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open map.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error opening map: $e')),
      );
    }
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
  }

  void showComments(String reportId) {
    showDialog(
      context: context,
      builder: (context) {
        return StreamBuilder<DocumentSnapshot>(
          stream: commentsRef.doc(reportId).snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData || !snapshot.data!.exists) {
              return AlertDialog(
                title: const Text("Comments"),
                content: const Text("No comments yet."),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text("Close"),
                  ),
                ],
              );
            }

            final commentData =
                snapshot.data!.data() as Map<String, dynamic>?;

            final rawComments =
                commentData?['Comments'] as List<dynamic>? ?? [];
            final comments = rawComments
                .map((item) {
                  if (item is Map) {
                    return item['text']?.toString() ?? '';
                  }
                  return item?.toString() ?? '';
                })
                .where((text) => text.isNotEmpty)
                .toList();

            return AlertDialog(
              title: const Text("Comments"),
              content: SizedBox(
                width: double.maxFinite,
                child: comments.isEmpty
                    ? const Text("No comments yet.")
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: comments.length,
                        itemBuilder: (context, index) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text("- ${comments[index]}"),
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Close"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Admin Reports"),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: "Sign Out",
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await signOut();
              messenger.showSnackBar(
                const SnackBar(content: Text('Signed out successfully')),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: reportsRef.orderBy('Time', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final List<QueryDocumentSnapshot> reports = List.of(snapshot.data!.docs);

          if (reports.isEmpty) {
            return const Center(child: Text("No reports found"));
          }

          // Sort: Pending SOS first, then other Pending, then Solved (newest first per tier)
          reports.sort((a, b) {
            final dataA = a.data() as Map<String, dynamic>? ?? {};
            final dataB = b.data() as Map<String, dynamic>? ?? {};
            final rankA = reportPriorityRank(
              dataA['Status']?.toString() ?? 'Pending',
              dataA['Type']?.toString() ?? '',
            );
            final rankB = reportPriorityRank(
              dataB['Status']?.toString() ?? 'Pending',
              dataB['Type']?.toString() ?? '',
            );
            if (rankA != rankB) return rankA.compareTo(rankB);
            final timeA = (dataA['Time'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
            final timeB = (dataB['Time'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
            return timeB.compareTo(timeA);
          });

          return ListView.builder(
            itemCount: reports.length,
            itemBuilder: (context, index) {
              final report = reports[index];
              final data = report.data() as Map<String, dynamic>? ?? {};
              final id = data['ID']?.toString() ?? report.id;
              final geoPoint = data['GeoPoint'] as GeoPoint?;
              final status = data['Status']?.toString() ?? 'Pending';
              final type = data['Type']?.toString() ?? '';
              final details = data['Details']?.toString() ?? '';
              final username = data['Username']?.toString() ?? '';
              final location = data['Location']?.toString() ?? '';

              Color cardColor;
              if (status == 'Pending' && type == 'SOS') {
                cardColor = Colors.redAccent.shade100;
              } else if (status == 'Pending') {
                cardColor = Colors.red.shade50;
              } else {
                cardColor = Colors.green.shade50;
              }

              final statusColor =
                  status == 'Pending' ? Colors.red : Colors.green;

              return Card(
                color: cardColor,
                margin:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Report Info
                      Text(
                        "ID: $id",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text("Details: $details"),
                      Text("Type: $type"),
                      Row(
                        children: [
                          const Text("Location: "),
                          Expanded(
                            child: geoPoint != null
                                ? GestureDetector(
                                    onTap: () => openMap(geoPoint),
                                    child: Text(
                                      location,
                                      style: const TextStyle(
                                        color: Colors.blue,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  )
                                : Text(location),
                          ),
                        ],
                      ),
                      Text(
                        "Status: $status",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                      Text("User: $username"),
                      const SizedBox(height: 8),

                      // Responsive Buttons
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => showComments(id),
                            icon: const Icon(Icons.comment,
                                color: Colors.white),
                            label: const Text('View Comments'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                            ),
                          ),
                          if (status == 'Pending')
                            ElevatedButton.icon(
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                try {
                                  await reportsRef
                                      .doc(report.id)
                                      .update({'Status': 'Solved'});
                                  messenger.showSnackBar(
                                    const SnackBar(
                                        content:
                                            Text('Marked as Resolved')),
                                  );
                                } catch (e) {
                                  messenger.showSnackBar(
                                    SnackBar(content: Text('Error: $e')),
                                  );
                                }
                              },
                              icon: const Icon(Icons.check,
                                  color: Colors.white),
                              label: const Text('Mark as Resolved'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          if (status == 'Solved')
                            ElevatedButton.icon(
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                try {
                                  await reportsRef
                                      .doc(report.id)
                                      .update({'Status': 'Pending'});
                                  messenger.showSnackBar(
                                    const SnackBar(
                                        content:
                                            Text('Marked as Unresolved')),
                                  );
                                } catch (e) {
                                  messenger.showSnackBar(
                                    SnackBar(content: Text('Error: $e')),
                                  );
                                }
                              },
                              icon: const Icon(Icons.undo,
                                  color: Colors.white),
                              label: const Text('Mark as Unresolved'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                                foregroundColor: Colors.white,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}