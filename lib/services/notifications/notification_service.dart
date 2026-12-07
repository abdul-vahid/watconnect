import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:whatsapp/main.dart';
import 'package:whatsapp/react_side/chat/controller/chat_controller.dart';
import 'package:whatsapp/react_side/chat/page/whatsapp_chat_page.dart';
import 'package:whatsapp/react_side/lead/controller/lead_list_controller.dart';
import 'package:whatsapp/salesforce/controller/chat_message_controller.dart';
import 'package:whatsapp/salesforce/controller/drawer_controller.dart';
import 'package:whatsapp/salesforce/screens/sf_notification_screen.dart';
import 'package:whatsapp/utils/app_constants.dart';

class NotificationService {
  static final _firebaseMessaging = FirebaseMessaging.instance;
  static final _localNotifications = FlutterLocalNotificationsPlugin();

  static void _log(String message) {
    debugPrint('🔔 [NOTIFICATION] $message');
  }

  static Future<void> init() async {
    _log('========================================');
    _log('NotificationService.init() START');
    _log('========================================');

    await _requestPermission();
    await _initLocalNotifications();
    _configureFCMListeners();

    _log('NotificationService.init() COMPLETED');
  }

  // ================= REQUEST PERMISSION =================

  static Future<void> _requestPermission() async {
    _log('Requesting Firebase notification permission...');

    final settings = await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    _log('Permission status: ${settings.authorizationStatus}');
    _log('Alert: ${settings.alert}');
    _log('Badge: ${settings.badge}');
    _log('Sound: ${settings.sound}');
  }

  // ================= HANDLE KILLED STATE =================

  static Future<void> handleInitialMessage() async {
    _log('========================================');
    _log('Checking notification from KILLED state...');
    _log('========================================');

    final message = await FirebaseMessaging.instance.getInitialMessage();

    if (message == null) {
      _log('No initial notification found.');
      return;
    }

    _log('App opened from KILLED state');
    _log('RemoteMessage: $message');
    _log('Message ID: ${message.messageId}');
    _log('Message data: ${message.data}');
    _log('Notification object: ${message.notification}');
    _log('Notification title: ${message.notification?.title}');
    _log('Notification body: ${message.notification?.body}');
    _log('Android imageUrl: ${message.notification?.android?.imageUrl}');
    _log('Data title: ${message.data['title']}');
    _log('Data body: ${message.data['body']}');
    _log('Data fileUrl: ${message.data['fileUrl']}');

    final payloadData = Map<String, dynamic>.from(message.data);

    payloadData['title'] =
        message.notification?.title ?? message.data['title'];

    _log('Payload after adding title: $payloadData');
    _log('Payload title: ${payloadData['title']}');

    await _handleNavigation(
      payloadData,
      shouldwait: true,
    );
  }

  // ================= LOCAL NOTIFICATIONS =================

  static Future<void> _initLocalNotifications() async {
    _log('Initializing local notifications...');

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();

    const settings = InitializationSettings(
      android: android,
      iOS: ios,
    );

    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    _log('Local notifications initialized.');
  }

  // ================= FCM LISTENERS =================

  static void _configureFCMListeners() {
    _log('Configuring FCM listeners...');

    FirebaseMessaging.onMessage.listen((message) {
      _log('========================================');
      _log('FCM onMessage TRIGGERED');
      _log('========================================');

      _log('RemoteMessage: $message');
      _log('Message ID: ${message.messageId}');
      _log('Message data: ${message.data}');
      _log('Notification: ${message.notification}');
      _log('Notification title: ${message.notification?.title}');
      _log('Notification body: ${message.notification?.body}');
      _log('Android imageUrl: ${message.notification?.android?.imageUrl}');
      _log('Data title: ${message.data['title']}');
      _log('Data body: ${message.data['body']}');
      _log('Data fileUrl: ${message.data['fileUrl']}');

      _showNotification(message);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _log('========================================');
      _log('FCM onMessageOpenedApp TRIGGERED');
      _log('========================================');

      _log('RemoteMessage: $message');
      _log('Message ID: ${message.messageId}');
      _log('Message data: ${message.data}');
      _log('Notification: ${message.notification}');
      _log('Notification title: ${message.notification?.title}');
      _log('Notification body: ${message.notification?.body}');
      _log('Android imageUrl: ${message.notification?.android?.imageUrl}');
      _log('Data title: ${message.data['title']}');
      _log('Data body: ${message.data['body']}');
      _log('Data fileUrl: ${message.data['fileUrl']}');

      final payloadData = Map<String, dynamic>.from(message.data);

      payloadData['title'] =
          message.notification?.title ?? message.data['title'];

      _log('Navigation payload: $payloadData');
      _log('Navigation title: ${payloadData['title']}');

      _handleNavigation(payloadData);
    });

    _log('FCM listeners configured.');
  }

  // ================= SHOW NOTIFICATION =================

  static Future<void> _showNotification(RemoteMessage message) async {
    _log('========================================');
    _log('_showNotification() START');
    _log('========================================');

    _log('FULL REMOTE MESSAGE: $message');
    _log('MESSAGE DATA: ${message.data}');
    _log('MESSAGE NOTIFICATION: ${message.notification}');
    _log('MESSAGE ID: ${message.messageId}');

    final notificationTitle = message.notification?.title;
    final notificationBody = message.notification?.body;

    _log('Notification title: $notificationTitle');
    _log('Notification body: $notificationBody');

    _log('Data title: ${message.data['title']}');
    _log('Data body: ${message.data['body']}');
    _log('Data lead_id: ${message.data['lead_id']}');
    _log('Data lead_name: ${message.data['lead_name']}');
    _log('Data full_number: ${message.data['full_number']}');
    _log('Data fileUrl: ${message.data['fileUrl']}');

    final ctx = navigatorKey.currentContext;

    _log('Navigator context available: ${ctx != null}');

    final prefs = await SharedPreferences.getInstance();

    String sfLoginType =
        prefs.getString(SharedPrefsConstants.sfAccessToken) ?? "";

    _log(
      'SF login token exists: ${sfLoginType.isNotEmpty}',
    );

    if (sfLoginType.isNotEmpty && ctx != null) {
      _log('SF user detected. Updating message history...');

      ChatMessageController cmProvider =
          Provider.of(ctx, listen: false);

      DashBoardController dbController =
          Provider.of(ctx, listen: false);

      final usrNumber =
          dbController.selectedContactInfo?.whatsappNumber ?? "";

      _log('Selected WhatsApp number: $usrNumber');

      Future.delayed(
        const Duration(milliseconds: 1),
        () async {
          _log('Calling messageHistoryApiCall()...');

          await cmProvider.messageHistoryApiCall(
            userNumber: usrNumber,
            isFirstTime: false,
          );

          _log('messageHistoryApiCall() completed.');
        },
      );
    }

    String? filePath;

    final imageUrl =
        message.data['fileUrl'] ??
        message.notification?.android?.imageUrl;

    _log('Image URL resolved as: $imageUrl');

    if (imageUrl != null && imageUrl.isNotEmpty) {
      try {
        _log('Downloading notification image...');

        filePath = await _downloadAndSaveFile(
          imageUrl,
          'notif_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );

        _log('Downloaded image path: $filePath');
      } catch (e, stackTrace) {
        _log('Image download ERROR: $e');
        _log('StackTrace: $stackTrace');
      }
    } else {
      _log('No notification image found.');
    }

    final androidDetails = AndroidNotificationDetails(
      'spark',
      'Spark',
      channelDescription: 'Spark',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      largeIcon:
          filePath != null ? FilePathAndroidBitmap(filePath) : null,
      styleInformation: filePath != null
          ? BigPictureStyleInformation(
              FilePathAndroidBitmap(filePath),
              contentTitle: notificationTitle ?? "",
              summaryText: notificationBody ?? "",
            )
          : null,
    );

    final iosDetails = DarwinNotificationDetails(
      attachments: filePath != null
          ? [DarwinNotificationAttachment(filePath)]
          : null,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final payloadData =
        Map<String, dynamic>.from(message.data);

    payloadData['title'] =
        notificationTitle ?? message.data['title'];

    _log('========================================');
    _log('LOCAL NOTIFICATION DATA');
    _log('========================================');
    _log('Payload data: $payloadData');
    _log('Payload title: ${payloadData['title']}');
    _log('Payload body: ${notificationBody ?? message.data['body']}');
    _log('Payload JSON: ${jsonEncode(payloadData)}');

    final notificationId = message.hashCode;

    _log('Local notification ID: $notificationId');

    await _localNotifications.show(
      notificationId,
      payloadData['title'],
      notificationBody ?? message.data['body'],
      details,
      payload: jsonEncode(payloadData),
    );

    _log('Local notification SHOW completed.');
    _log('========================================');
  }

  // ================= NOTIFICATION TAP =================

  static void _onNotificationTap(
    NotificationResponse response,
  ) async {
    _log('========================================');
    _log('LOCAL NOTIFICATION TAPPED');
    _log('========================================');

    _log('Notification ID: ${response.id}');
    _log('Notification payload: ${response.payload}');
    _log('Action ID: ${response.actionId}');
    _log('Input: ${response.input}');

    if (response.payload == null ||
        response.payload!.isEmpty) {
      _log('Payload is NULL or EMPTY.');
      return;
    }

    final map = safeStringToMap(response.payload!);

    _log('Parsed payload map: $map');
    _log('Parsed title: ${map['title']}');
    _log('Parsed body: ${map['body']}');
    _log('Parsed lead_id: ${map['lead_id']}');
    _log('Parsed lead_name: ${map['lead_name']}');
    _log('Parsed full_number: ${map['full_number']}');

    await _handleNavigation(map);
  }

  // ================= HANDLE NAVIGATION =================

  static Future<void> _handleNavigation(
    Map<String, dynamic> data, {
    bool shouldwait = false,
  }) async {
    _log('========================================');
    _log('_handleNavigation() START');
    _log('========================================');

    _log('RAW NAVIGATION DATA: $data');
    _log('RAW TITLE: ${data['title']}');
    _log('RAW BODY: ${data['body']}');
    _log('RAW lead_id: ${data['lead_id']}');
    _log('RAW lead_name: ${data['lead_name']}');
    _log('RAW full_number: ${data['full_number']}');
    _log('shouldwait: $shouldwait');

    final ctx = navigatorKey.currentContext;

    _log('Navigator context available: ${ctx != null}');

    if (ctx == null) {
      _log('ERROR: Navigator context is NULL.');
      return;
    }

    final finJson = cleanMap(data);

    _log('========================================');
    _log('CLEANED NAVIGATION DATA');
    _log('========================================');

    _log('Cleaned data: $finJson');
    _log('Cleaned title: ${finJson['title']}');
    _log('Cleaned body: ${finJson['body']}');
    _log('Cleaned lead_id: ${finJson['lead_id']}');
    _log('Cleaned lead_name: ${finJson['lead_name']}');
    _log('Cleaned full_number: ${finJson['full_number']}');

    final prefs = await SharedPreferences.getInstance();

    String sfLoginType =
        prefs.getString(SharedPrefsConstants.sfAccessToken) ?? "";

    _log(
      'SF login token exists: ${sfLoginType.isNotEmpty}',
    );

    if (sfLoginType.isNotEmpty) {
      _log('Handling notification as Salesforce notification.');

      DashBoardController db =
          Provider.of(ctx, listen: false);

      _log('Calling sfNotificationHistoryApiCall()...');

      await db.sfNotificationHistoryApiCall();

      _log('sfNotificationHistoryApiCall() completed.');

      bool isOnChat =
          prefs.getBool("isOnSFChatPage") ?? false;

      _log('isOnSFChatPage: $isOnChat');

      if (!isOnChat) {
        _log('User is NOT on SF chat page.');

        if (shouldwait) {
          _log('Killed state detected. Waiting 3500ms before navigation.');

          Future.delayed(
            const Duration(milliseconds: 3500),
            () {
              _log('Navigating to SfNotificationScreen...');
              _log('SF leadId: ${finJson['full_number']}');

              Navigator.push(
                ctx,
                MaterialPageRoute(
                  builder: (_) => SfNotificationScreen(
                    leadId: finJson['full_number'],
                  ),
                ),
              );
            },
          );
        } else {
          _log('Navigating immediately to SfNotificationScreen.');
          _log('SF leadId: ${finJson['full_number']}');

          Navigator.push(
            ctx,
            MaterialPageRoute(
              builder: (_) => SfNotificationScreen(
                leadId: finJson['full_number'],
              ),
            ),
          );
        }
      } else {
        _log(
          'User is already on SF Chat page. Navigation skipped.',
        );
      }
    } else {
      _log('Handling notification as WhatsApp notification.');

      if (shouldwait) {
        _log(
          'Killed state detected. Waiting 3500ms before navigation.',
        );

        Future.delayed(
          const Duration(milliseconds: 3500),
          () async {
            _log('Starting WhatsApp navigation after delay.');

            final ctrl = ctx.read<ChatController>();
            final leadCtrl = ctx.read<LeadListController>();

            final number =
                "+${finJson['full_number']}";

            _log('Setting selected lead number: $number');

            await ctrl.setSelectedLeadNumber(number);

            _log('Getting lead detail...');
            _log('Lead ID: ${finJson['lead_id']}');

            await leadCtrl.getLeadDetail(
              finJson['lead_id'],
            );

            _log('Lead detail API completed.');

            _log('Navigating to WhatsappChatPage.');
            _log(
              'Chat name: ${finJson['title'] ?? finJson['lead_name']}',
            );
            _log('Chat number: $number');
            _log('Chat leadId: ${finJson['lead_id']}');

            Navigator.push(
              ctx,
              MaterialPageRoute(
                builder: (_) => WhatsappChatPage(
                  name: finJson['title'] ??
                      finJson['lead_name'],
                  number: number,
                  leadId: finJson['lead_id'],
                ),
              ),
            );
          },
        );
      } else {
        _log('Starting immediate WhatsApp navigation.');

        final ctrl = ctx.read<ChatController>();
        final leadCtrl = ctx.read<LeadListController>();

        final number =
            "+${finJson['full_number']}";

        _log('Setting selected lead number: $number');

        await ctrl.setSelectedLeadNumber(number);

        _log('Getting lead detail...');
        _log('Lead ID: ${finJson['lead_id']}');

        await leadCtrl.getLeadDetail(
          finJson['lead_id'],
        );

        _log('Lead detail API completed.');

        _log('Navigating to WhatsappChatPage.');
        _log(
          'Chat name: ${finJson['title'] ?? finJson['lead_name']}',
        );
        _log('Chat number: $number');
        _log('Chat leadId: ${finJson['lead_id']}');

        Navigator.push(
          ctx,
          MaterialPageRoute(
            builder: (_) => WhatsappChatPage(
              name: finJson['title'] ??
                  finJson['lead_name'],
              number: number,
              leadId: finJson['lead_id'],
            ),
          ),
        );
      }
    }

    _log('========================================');
    _log('_handleNavigation() END');
    _log('========================================');
  }

  // ================= TOKEN =================

  static Future<String?> getToken() async {
    _log('Getting FCM token...');

    final token = await _firebaseMessaging.getToken();

    _log('FCM TOKEN: $token');

    return token;
  }

  // ================= DOWNLOAD FILE =================

  static Future<String?> _downloadAndSaveFile(
    String url,
    String fileName,
  ) async {
    try {
      _log('Downloading file from URL: $url');
      _log('File name: $fileName');

      final directory = await getTemporaryDirectory();

      _log('Temporary directory: ${directory.path}');

      final filePath =
          '${directory.path}/$fileName';

      final response =
          await http.get(Uri.parse(url));

      _log(
        'Image response status code: ${response.statusCode}',
      );

      _log(
        'Image response bytes: ${response.bodyBytes.length}',
      );

      final file = File(filePath);

      await file.writeAsBytes(
        response.bodyBytes,
      );

      _log('File saved successfully: $filePath');

      return filePath;
    } catch (e, stackTrace) {
      _log('Download file ERROR: $e');
      _log('StackTrace: $stackTrace');

      return null;
    }
  }

  // ================= CLEAN MAP =================

  static Map<String, dynamic> cleanMap(Map raw) {
    _log('cleanMap() input: $raw');

    final Map<String, dynamic> result = {};

    raw.forEach((key, value) {
      final newKey =
          key.toString().replaceAll('"', '');

      if (value is String) {
        result[newKey] =
            value.replaceAll('"', '');
      } else if (value is Map) {
        result[newKey] =
            cleanMap(value);
      } else if (value is List) {
        result[newKey] = value.map((e) {
          if (e is Map) {
            return cleanMap(e);
          }

          if (e is String) {
            return e.replaceAll('"', '');
          }

          return e;
        }).toList();
      } else {
        result[newKey] = value;
      }
    });

    _log('cleanMap() output: $result');

    return result;
  }

  // ================= SAFE JSON =================

  static Map<String, dynamic> safeStringToMap(
    String input,
  ) {
    _log('safeStringToMap() input: $input');

    try {
      final decoded = jsonDecode(input);

      _log('Decoded payload: $decoded');
      _log('Decoded payload type: ${decoded.runtimeType}');

      if (decoded is Map<String, dynamic>) {
        _log('Decoded payload is valid Map.');
        return decoded;
      }
    } catch (e, stackTrace) {
      _log('safeStringToMap ERROR: $e');
      _log('StackTrace: $stackTrace');
    }

    _log('Returning empty map.');

    return {};
  }
}