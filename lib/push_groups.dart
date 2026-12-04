import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// No private inbox content is put into background messages or stored on the lock screen.
const smartRsvpGroup = 'nsrsvp';
const smartRsvpSummaryId = 2147483000;

Future<void> showSmartRsvpNotification(FlutterLocalNotificationsPlugin plugin, RemoteMessage message) async {
  if (message.data['screen'] != 'notifications') return;
  final count = int.tryParse(message.data['batch_count'] ?? '') ?? 1;
  final sound = message.data['sound'] != '0';
  final vibrate = message.data['vibration'] != '0';
  final cursor = int.tryParse(message.data['cursor'] ?? '');
  final identity = cursor != null && cursor > 0 ? cursor : (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch);
  final id = (identity & 0x7fffffff) % 2000000000 + 1;
  final channel = 'nsrsvp_group_v34_${sound ? 'sound' : 'silent'}_${vibrate ? 'vibrate' : 'still'}';
  final title = message.notification?.title ?? (count > 1 ? '$count new notifications' : 'New notification');
  final body = message.notification?.body ?? 'Open Smart RSVP to view your updates.';
  await plugin.show(id, title, body, NotificationDetails(
    android: AndroidNotificationDetails(channel, 'Smart RSVP alerts', importance: Importance.high, priority: Priority.high,
      groupKey: smartRsvpGroup, groupAlertBehavior: GroupAlertBehavior.children, playSound: sound, enableVibration: vibrate,
      visibility: NotificationVisibility.private, icon: 'nsrsvp_notification'),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: sound, threadIdentifier: smartRsvpGroup),
  ), payload: 'notifications');
  if (Platform.isAndroid) {
    // Stable summary id keeps children under one expandable OS notification group.
    await plugin.show(smartRsvpSummaryId, 'Smart RSVP', 'Open to view notification updates', const NotificationDetails(
      android: AndroidNotificationDetails('nsrsvp_group_summary_v34', 'Smart RSVP notification group', importance: Importance.low,
        groupKey: smartRsvpGroup, setAsGroupSummary: true, groupAlertBehavior: GroupAlertBehavior.children,
        playSound: false, enableVibration: false, onlyAlertOnce: true, visibility: NotificationVisibility.private,
        icon: 'nsrsvp_notification'),
    ), payload: 'notifications');
  }
}

@pragma('vm:entry-point')
Future<void> smartRsvpBackgroundMessage(RemoteMessage message) async {
  // Only Android build34+ requests data-only grouped pushes. OS-rendered messages
  // must not be duplicated here; iOS uses APNs thread-id grouping instead.
  if (!Platform.isAndroid || message.notification != null || message.data['grouped'] != '1' || message.data['screen'] != 'notifications') return;
  await Firebase.initializeApp();
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('nsrsvp_notification')));
  await showSmartRsvpNotification(plugin, message);
}
