import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:focus_detector/focus_detector.dart';
import 'package:flutter_sound/flutter_sound.dart' as fs;
import 'package:flutter_sound/flutter_sound.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

import 'package:whatsapp/salesforce/controller/business_number_controller.dart';
import 'package:whatsapp/salesforce/controller/chat_message_controller.dart';
import 'package:whatsapp/salesforce/controller/drawer_controller.dart';
import 'package:whatsapp/salesforce/controller/sf_file_upload_controller.dart';
import 'package:whatsapp/salesforce/controller/template_controller.dart';
import 'package:whatsapp/salesforce/model/chat_history_model.dart';
import 'package:whatsapp/salesforce/model/drawer_list_item_model.dart';
import 'package:whatsapp/salesforce/model/template_model.dart';
import 'package:whatsapp/salesforce/widget/chat_bubble.dart';
import 'package:whatsapp/salesforce/widget/chat_buttons.dart';
import 'package:whatsapp/salesforce/widget/chat_date_lable.dart';
import 'package:whatsapp/salesforce/widget/custom_bottom_sheet.dart';
import 'package:whatsapp/salesforce/widget/custom_drop_down.dart';
import 'package:whatsapp/salesforce/widget/header_type_preview.dart';
import 'package:whatsapp/salesforce/widget/multi_select_bottom_sheet.dart';
import 'package:whatsapp/salesforce/widget/pick_media_buttons.dart';
import 'package:whatsapp/salesforce/widget/sf_chat_appbar.dart';
import 'package:whatsapp/utils/app_color.dart';
import 'package:whatsapp/utils/app_constants.dart';
import 'package:whatsapp/utils/function_lib.dart';
import 'package:whatsapp/view_models/user_list_vm.dart';

// ---------------------------------------------------------------------------
// Globals
// ---------------------------------------------------------------------------

final GlobalKey<FormState> _addTemplateFormKey = GlobalKey<FormState>();

// ---------------------------------------------------------------------------
// Widget
// ---------------------------------------------------------------------------

class SfMessageChatScreen extends StatefulWidget {
  final List<SfDrawerItemModel>? pinnedLeadsList;
  final bool isFromRecentChat;

  const SfMessageChatScreen({
    super.key,
    this.pinnedLeadsList,
    this.isFromRecentChat = false,
  });

  @override
  State<SfMessageChatScreen> createState() => _SfMessageChatScreenState();
}

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

class _SfMessageChatScreenState extends State<SfMessageChatScreen> {
  // Controllers & state
  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FlutterSoundRecorder _recorder = FlutterSoundRecorder();
  final FlutterSoundPlayer _player = FlutterSoundPlayer();

  IO.Socket? _socket;
  StreamSubscription? _previewPlayerSubscription;

  String? _audioPath;
  int _previousChatLength = 0;
  bool _hasCalls = false;

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    _checkCallsModule();
    _initializeAudio();
    _resetFileState();
  }

  @override
  void dispose() {
    _disconnectSocket();
    _recorder.closeRecorder();
    _player.closePlayer();
    _previewPlayerSubscription?.cancel();
    _msgController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Initialisation helpers
  // ---------------------------------------------------------------------------

  Future<void> _checkCallsModule() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(SharedPrefsConstants.sfNodeToken) ?? '';
    if (token.isEmpty) return;

    final decoded = Map<String, dynamic>.from(JwtDecoder.decode(token));
    final modules = (decoded['modules'] as List? ?? [])
        .map((e) => e['name'].toString())
        .toList();

    if (mounted) setState(() => _hasCalls = modules.contains('Calls'));
  }

  Future<void> _initializeAudio() async {
    await _player.openPlayer();
    await _recorder.openRecorder();
  }

  void _resetFileState() {
    final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
    final fileCtrl = Provider.of<SfFileUploadController>(context, listen: false);
    chatCtrl.setSelectedFile(null);
    chatCtrl.resetMsgDeleteList();
    fileCtrl.resetFileUpload();
  }

  // ---------------------------------------------------------------------------
  // Scroll
  // ---------------------------------------------------------------------------

void _scrollToBottom({bool animated = true}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!_scrollController.hasClients) return;

    if (animated) {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(0.0);
    }
  });
}

  // ---------------------------------------------------------------------------
  // Socket
  // ---------------------------------------------------------------------------

  Future<void> _connectSocket() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(SharedPrefsConstants.sfNodeToken) ?? '';
    final busNum = prefs.getString(SharedPrefsConstants.sfBusinessNumber) ?? '';

    if (token.isEmpty || busNum.isEmpty) {
      log('❌ Missing token or business number for socket connection');
      return;
    }

    final decoded = Map<String, dynamic>.from(JwtDecoder.decode(token));
    final devId = await getDeviceId();
    final busNumCtrl =
        Provider.of<BusinessNumberController>(context, listen: false);

    decoded.addAll({
      'business_numbers': busNumCtrl.sfAllBusNums,
      'businessNumber': busNum,
      'userId': decoded['id'],
      'deviceId': devId,
    });

    try {
      _socket = IO.io(
        'https://admin.watconnect.com',
        IO.OptionBuilder()
            .setTransports(['websocket', 'polling'])
            .setPath('/ibs/socket.io')
            .setExtraHeaders({
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            })
            .setQuery({'token': token})
            .enableForceNew()
            .enableReconnection()
            .setReconnectionAttempts(5)
            .setReconnectionDelay(1000)
            .setTimeout(20000)
            .build(),
      );

      _socket!
        ..onConnect((_) {
          log('✅ Socket connected – id: ${_socket!.id}');
          _socket!.emitWithAck('setup', decoded, ack: (r) => log('Setup ack: $r'));
        })
        ..onConnectError((e) => log('❌ Socket connect error: $e'))
        ..onError((e) => log('⚠️ Socket error: $e'))
        ..onDisconnect((r) => log('🔌 Socket disconnected: $r'))
        ..on('receivedwhatsappmessage', (_) => _onNewMessage())
        ..connect();
    } catch (e, st) {
      log('❌ Socket exception: $e\n$st');
    }
  }

  void _disconnectSocket() {
    _socket?.disconnect();
    _socket = null;
  }

  Future<void> _onNewMessage() async {
    final dbCtrl = Provider.of<DashBoardController>(context, listen: false);
    final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
    final number = dbCtrl.selectedContactInfo?.whatsappNumber ?? '';
    if (number.isEmpty) return;

    await Future.delayed(const Duration(milliseconds: 1000));
    await chatCtrl.messageHistoryApiCall(userNumber: number, isFirstTime: false);
    _scrollToBottom();
  }

  // ---------------------------------------------------------------------------
  // Focus handlers
  // ---------------------------------------------------------------------------

  Future<void> _onFocusGained() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isOnSFChatPage', true);

    final dbCtrl = Provider.of<DashBoardController>(context, listen: false);
    final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
    final number = dbCtrl.selectedContactInfo?.whatsappNumber ?? '';

    _connectSocket();

    // Two fetches – immediate and with delay – to handle race conditions
    await chatCtrl.messageHistoryApiCall(userNumber: number, isFirstTime: false);
    _scrollToBottom();

    await Future.delayed(const Duration(milliseconds: 1500));
    await chatCtrl.messageHistoryApiCall(userNumber: number, isFirstTime: false);
    _scrollToBottom();
  }

  Future<void> _onFocusLost() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isOnSFChatPage', false);
    _disconnectSocket();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: AppColor.navBarIconColor,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
    );

    return Consumer<ChatMessageController>(
      builder: (context, chatCtrl, _) {
        final currentLength = chatCtrl.chatHistoryList.length;
        if (currentLength > _previousChatLength && chatCtrl.msgDeleteList.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
        }
        _previousChatLength = currentLength;

        return GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: FocusDetector(
            onFocusGained: _onFocusGained,
            onFocusLost: _onFocusLost,
            child: SafeArea(
              child: Scaffold(
                backgroundColor: Colors.white,
                resizeToAvoidBottomInset: true,
                appBar: SfChatAppBar(hasCalls: _hasCalls),
                body: Container(
                  decoration: const BoxDecoration(
                    image: DecorationImage(
                      image: AssetImage('assets/images/wp.png'),
                      fit: BoxFit.cover,
                    ),
                  ),
                  child: Stack(
                    children: [
                      RefreshIndicator(
                        onRefresh: () => Future.delayed(const Duration(seconds: 1)),
                        child: _buildPageBody(chatCtrl),
                      ),
                      _buildMultiSelectOverlay(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Overlay: multi-select bottom sheet
  // ---------------------------------------------------------------------------

  Widget _buildMultiSelectOverlay() {
    return Consumer<ChatMessageController>(
      builder: (context, chatCtrl, _) {
        if (!chatCtrl.isMultiSelectMode || chatCtrl.selectedMessages.isEmpty) {
          return const SizedBox.shrink();
        }
        final selected = chatCtrl.chatHistoryList
            .where((m) => chatCtrl.selectedMessages.contains(m.id))
            .toList();

        return Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: MultiSelectBottomSheet(
            selectedMessages: selected,
            allMessages: chatCtrl.chatHistoryList,
            chatId: '',
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Page body
  // ---------------------------------------------------------------------------

  Widget _buildPageBody(ChatMessageController chatCtrl) {
    return Column(
      children: [
        _buildPinnedList(),
        const SizedBox(height: 10),
        Expanded(child: _buildChatCard(chatCtrl)),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Pinned contacts strip
  // ---------------------------------------------------------------------------

  Widget _buildPinnedList() {
    final list = widget.pinnedLeadsList;
    if (list == null || list.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 15, left: 15, right: 15),
      child: SizedBox(
        height: 90,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: list.length,
          itemBuilder: (context, index) => GestureDetector(
            onTap: () => _onPinnedContactTap(index),
            child: SizedBox(
              width: 60,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: AppColor.navBarIconColor,
                    child: Text(
                      list[index].name?.isNotEmpty == true
                          ? list[index].name![0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        fontSize: 20,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    list[index].name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onPinnedContactTap(int index) async {
    final dbCtrl = Provider.of<DashBoardController>(context, listen: false);
    final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);

    SfDrawerItemModel contact;
    if (widget.isFromRecentChat) {
      contact = dbCtrl.sfPinnedRecentChatList[index];
    } else {
      contact = widget.pinnedLeadsList![index];
    }

    final phone = '${contact.countryCode ?? ''}${contact.whatsappNumber ?? ''}';
    dbCtrl
      ..setSelectedPinnedInfo(null)
      ..setSelectedContaactInfo(contact);

    await chatCtrl.messageHistoryApiCall(userNumber: phone, isFirstTime: true);
  }

  // ---------------------------------------------------------------------------
  // Chat card (white rounded container)
  // ---------------------------------------------------------------------------

  Widget _buildChatCard(ChatMessageController chatCtrl) {
    return Container(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: 5,
            spreadRadius: 3,
            offset: const Offset(2, 4),
          ),
        ],
        color: Colors.white,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(30),
          topRight: Radius.circular(30),
        ),
      ),
      child: Column(
        children: [
          _buildCardHeader(chatCtrl),
          const Divider(height: 1),
          Expanded(child: _buildMessageList(chatCtrl)),
          _buildMessageInputArea(),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Card header row
  // ---------------------------------------------------------------------------

  Widget _buildCardHeader(ChatMessageController chatCtrl) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundImage:
                NetworkImage('https://www.w3schools.com/w3images/avatar2.png'),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Consumer<DashBoardController>(
              builder: (_, dbCtrl, __) => Text(
                dbCtrl.selectedContactInfo?.name ?? '',
                style: const TextStyle(color: Colors.black),
              ),
            ),
          ),
          // Delete selected messages button
          if (chatCtrl.msgDeleteList.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.black),
              onPressed: () {
                final dbCtrl =
                    Provider.of<DashBoardController>(context, listen: false);
                final code =
                    dbCtrl.selectedContactInfo?.countryCode ?? '91';
                final num = dbCtrl.selectedContactInfo?.whatsappNumber ?? '';
                chatCtrl.chatMsgDeleteApiCall('$code$num');
              },
            ),
          // Overflow menu
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.black),
            onSelected: (value) {
              if (value == 'Clear Chat') _clearChat();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'Clear Chat', child: Text('Clear Chat')),
            ],
          ),
        ],
      ),
    );
  }

  void _clearChat() {
    final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
    final dbCtrl = Provider.of<DashBoardController>(context, listen: false);
    final code = dbCtrl.selectedContactInfo?.countryCode ?? '91';
    final num = dbCtrl.selectedContactInfo?.whatsappNumber ?? '';
    chatCtrl.deleteHistoryApiCall('$code$num');
  }

  // ---------------------------------------------------------------------------
  // Message list
  // ---------------------------------------------------------------------------

  Widget _buildMessageList(ChatMessageController chatCtrl) {
    if (chatCtrl.chatHistoryLoader) {
      return const Center(
        child: CircularProgressIndicator(color: AppColor.navBarIconColor),
      );
    }

    if (chatCtrl.chatHistoryList.isEmpty) {
      return const Center(
        child: Text(
          'No Chat Available..',
          style: TextStyle(color: Colors.black, fontSize: 16),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      key: const PageStorageKey<String>('chat_message_list'),
      itemCount: chatCtrl.chatHistoryList.length,
      itemBuilder: (context, index) =>
          _buildMessageItem(chatCtrl, index),
    );
  }

Widget _buildMessageItem(ChatMessageController chatCtrl, int index) {
  final item = chatCtrl.chatHistoryList[index];
  final rawDate = item.createdDate;

  if (rawDate == null || rawDate.isEmpty) {
    return const SizedBox.shrink();
  }

  DateTime currentTime;

  try {
    currentTime = DateTime.parse(rawDate).toLocal();
  } catch (e) {
    debugPrint('Invalid message date: $rawDate');
    return const SizedBox.shrink();
  }

 
  bool showDateLabel = index == chatCtrl.chatHistoryList.length - 1;

  if (!showDateLabel && index + 1 < chatCtrl.chatHistoryList.length) {
    final nextRaw = chatCtrl.chatHistoryList[index + 1].createdDate;

    if (nextRaw != null && nextRaw.isNotEmpty) {
      try {
        final previousTime = DateTime.parse(nextRaw).toLocal();

        showDateLabel = !_isSameDay(currentTime, previousTime);
      } catch (e) {
        debugPrint('Invalid previous message date: $nextRaw');
      }
    }
  }

  final tempBody = item.templateParams!.isEmpty
      ? (item.templateBody ?? '')
      : replaceTemplateParams(
          item.templateBody ?? '',
          item.templateParams ?? [],
        );

  final buttons =
      (item.button?.isNotEmpty ?? false) ? item.button : <ButtonItem>[];

  final hasAttachment = item.attachmentUrl != null &&
      item.attachmentUrl!.trim().isNotEmpty &&
      item.attachmentUrl != 'null';

  final hasContent =
      (item.message?.trim().isNotEmpty ?? false) ||
      (item.templateName?.trim().isNotEmpty ?? false) ||
      tempBody.trim().isNotEmpty ||
      hasAttachment;

  if (!hasContent) {
    return const SizedBox.shrink();
  }

  return Column(
    children: [
      if (showDateLabel)
        ChatDateLabel(date: currentTime),

      Padding(
        padding: const EdgeInsets.only(bottom: 15),
        child: ColoredBox(
          color: chatCtrl.msgDeleteList.contains(item.messageId ?? '')
              ? const Color(0xffE6E6E6)
              : Colors.transparent,
          child: ChatBubble(
            tempBody: tempBody,
            item: item,
            buttons: buttons,
            currentTime: currentTime,
          ),
        ),
      ),
    ],
  );
}


  // ---------------------------------------------------------------------------
  // Message input area
  // ---------------------------------------------------------------------------

  Widget _buildMessageInputArea() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: _buildSendRow(),
    );
  }

  Widget _buildSendRow() {
    return Consumer3<TemplateController, SfFileUploadController,
        ChatMessageController>(
      builder: (context, tempCtrl, fileCtrl, chatCtrl, _) {
        return Column(
          children: [
            const Divider(),
            if (chatCtrl.isRecording)
              const Row(
                children: [
                  Icon(Icons.fiber_manual_record, color: Colors.red),
                  SizedBox(width: 6),
                  Text('Recording...'),
                ],
              ),
            Row(
              children: [
                // Attachment
                IconButton(
                  icon: const Icon(Icons.attach_file),
                  onPressed: () => _showFilePicker(context),
                ),
                // File preview thumbnail
                _buildFilePreview(chatCtrl),
                // Text field
                Expanded(
                  child: TextField(
                    controller: _msgController,
                    maxLines: 3,
                    minLines: 1,
                    keyboardType: TextInputType.multiline,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      hintMaxLines: 1,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: const Color(0xffE6E6E6),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                // Mic button (press-and-hold)
                Listener(
                  onPointerDown: (_) => _startRecording(context),
                  onPointerUp: (_) => _stopRecording(),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color.fromARGB(255, 168, 205, 235),
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      chatCtrl.isRecording ? Icons.stop : Icons.mic_none_sharp,
                      color: chatCtrl.isRecording ? Colors.red : Colors.black,
                    ),
                  ),
                ),
                // Template button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: InkWell(
                    onTap: tempCtrl.getTempLoader ? null : () => _openTemplateSheet(context, tempCtrl),
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xff8BBCD0),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(10),
                      child: tempCtrl.getTempLoader
                          ? const SizedBox(
                              height: 25,
                              width: 25,
                              child: CircularProgressIndicator(color: Colors.white),
                            )
                          : const Icon(Icons.code, color: Colors.white),
                    ),
                  ),
                ),
                // Send button
                InkWell(
                  onTap: () => _onSendTap(chatCtrl),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(255, 76, 162, 189),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(10),
                    child: chatCtrl.sendMsgLoader || fileCtrl.fileUploadLoader
                        ? const SizedBox(
                            height: 25,
                            width: 25,
                            child: CircularProgressIndicator(color: Colors.white),
                          )
                        : const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _openTemplateSheet(
      BuildContext context, TemplateController tempCtrl) async {
    tempCtrl
      ..setSelectedTemp(null)
      ..setSelectedTempName('Select')
      ..setSeletcedTempCate('ALL');
    await tempCtrl.getTemplateApiCall(category: tempCtrl.selectedTempCategory);
    if (mounted) showTemplateBottomSheet(context);
  }

  // ---------------------------------------------------------------------------
  // File preview thumbnail
  // ---------------------------------------------------------------------------

  Widget _buildFilePreview(ChatMessageController chatCtrl) {
    final file = chatCtrl.selectedFile;
    if (file == null) return const SizedBox.shrink();

    final ext = file.path.split('.').last.toLowerCase();
    final isImage = ['jpg', 'jpeg', 'png', 'gif'].contains(ext);
    final isVideo = ['mp4', 'mov', 'avi', 'mkv'].contains(ext);
    final isAudio = ['mp3', 'aac', 'wav', 'm4a'].contains(ext);

    Widget content;
    if (isImage) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(file, width: 40, height: 40, fit: BoxFit.cover),
      );
    } else if (isVideo) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          color: Colors.black,
          child: const Center(
              child: Icon(Icons.play_arrow, color: Colors.white, size: 20)),
        ),
      );
    } else if (isAudio) {
      content = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: Colors.blue[100],
        ),
        child: const Center(child: Icon(Icons.audio_file, color: Colors.blue, size: 20)),
      );
    } else {
      final label = ext.length > 3 ? ext.substring(0, 3).toUpperCase() : ext.toUpperCase();
      content = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: Colors.grey[300],
        ),
        child: Center(
          child: Text(label,
              style: const TextStyle(
                  fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black)),
        ),
      );
    }

    return Container(
      width: 40,
      height: 40,
      margin: const EdgeInsets.only(right: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: Colors.grey[200],
      ),
      child: content,
    );
  }

  // ---------------------------------------------------------------------------
  // Send actions
  // ---------------------------------------------------------------------------

  Future<void> _onSendTap(ChatMessageController chatCtrl) async {
    FocusScope.of(context).unfocus();
    if (_msgController.text.isNotEmpty && chatCtrl.selectedFile == null) {
      await _sendMessage(_msgController.text.trim());
    } else if (chatCtrl.selectedFile != null) {
      await _sendFile();
    } else {
      EasyLoading.showToast('Type a message or select a file');
    }
  }

  Future<void> _sendMessage(String msg) async {
    if (msg.isEmpty) {
      EasyLoading.showToast('Type something.....',
          toastPosition: EasyLoadingToastPosition.center);
      return;
    }

    final dbCtrl = Provider.of<DashBoardController>(context, listen: false);
    final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);

    await chatCtrl.sendMessageApiCall(
      msg: msg,
      usrNumber: dbCtrl.selectedContactInfo?.whatsappNumber ?? '',
      code: dbCtrl.selectedContactInfo?.countryCode ?? '91',
    );

    _msgController.clear();
    _scrollToBottom();
    FocusScope.of(context).unfocus();
  }

  Future<void> _sendFile() async {
    final fileCtrl = Provider.of<SfFileUploadController>(context, listen: false);
    final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
    final dbCtrl = Provider.of<DashBoardController>(context, listen: false);

    final file = chatCtrl.selectedFile;
    if (file == null) {
      EasyLoading.showToast('No file selected');
      return;
    }

    final code = dbCtrl.selectedContactInfo?.countryCode ?? '91';
    final num = dbCtrl.selectedContactInfo?.whatsappNumber ?? '';

    EasyLoading.show(status: 'Sending file...', dismissOnTap: false);
    try {
      await fileCtrl.uploadFiledb(file, code, _msgController.text.trim(), num);
      chatCtrl.setSelectedFile(null);
      _msgController.clear();
      EasyLoading.dismiss();
      EasyLoading.showSuccess('File sent!');
      if (mounted) setState(() {});
    } catch (e) {
      EasyLoading.dismiss();
      EasyLoading.showError('Failed to send file');
      debugPrint('❌ Error sending file: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Audio recording
  // ---------------------------------------------------------------------------

  Future<void> _startRecording(BuildContext context) async {
    final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
    chatCtrl.setSelectedFile(null);

    var status = await Permission.microphone.status;

    if (status.isGranted) {
      await _beginRecording();
      return;
    }

    status = await Permission.microphone.request();
    if (status.isGranted) {
      await _beginRecording();
    } else {
      _showPermissionDialog(context);
    }
  }

  Future<void> _beginRecording() async {
    try {
      final dir = await getTemporaryDirectory();
      _audioPath =
          '${dir.path}/voice_msg_${DateTime.now().millisecondsSinceEpoch}.aac';

      await _recorder.startRecorder(toFile: _audioPath, codec: fs.Codec.aacADTS);

      final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
      chatCtrl.setRecordingStatus(true);
    } catch (e) {
      debugPrint('Recording start error: $e');
      EasyLoading.showToast('Failed to start recording');
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _recorder.stopRecorder();
      if (path == null) return;

      final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
      chatCtrl
        ..setSelectedFile(File(path))
        ..setRecordingStatus(false);

      await Future.delayed(const Duration(milliseconds: 300));
      await _showAudioPreviewDialog();
    } catch (e) {
      debugPrint('Recording stop error: $e');
      EasyLoading.showToast('Failed to stop recording');
    }
  }

  Future<void> _showAudioPreviewDialog() async {
    if (_audioPath == null) return;

    // Validate minimum duration
    final tempPlayer = AudioPlayer();
    Duration? duration;
    try {
      await tempPlayer.setFilePath(_audioPath!);
      duration = tempPlayer.duration;
    } finally {
      await tempPlayer.dispose();
    }

    if (duration == null || duration.inSeconds < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Audio must be at least 3 seconds long.')),
      );
      return;
    }

    await showDialog(
      context: context,
      builder: (_) => Consumer<ChatMessageController>(
        builder: (ctx, chatCtrl, __) {
          Future<void> play() async {
            await _player.startPlayer(
              fromURI: _audioPath!,
              codec: fs.Codec.aacADTS,
              whenFinished: () => chatCtrl.setPlayPreviewStatus(false),
            );
            chatCtrl.setPlayPreviewStatus(true);
          }

          Future<void> stop() async {
            await _player.stopPlayer();
            _previewPlayerSubscription?.cancel();
            chatCtrl.setPlayPreviewStatus(false);
          }

          return AlertDialog(
            title: const Text('Voice Message Preview'),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            content: IconButton(
              icon: Icon(
                chatCtrl.isPlayingPreview
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_fill,
                size: 48,
                color: AppColor.navBarIconColor,
              ),
              onPressed: () =>
                  chatCtrl.isPlayingPreview ? stop() : play(),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await stop();
                  if (chatCtrl.selectedFile != null) await _sendFile();
                  EasyLoading.showToast('Sending audio...');
                  if (mounted) Navigator.pop(ctx);
                },
                child: const Text('Send'),
              ),
              TextButton(
                onPressed: () {
                  stop();
                  chatCtrl
                    ..setPlayPreviewStatus(false)
                    ..setSelectedFile(null)
                    ..setRecordingStatus(false);
                  Navigator.pop(ctx);
                },
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showPermissionDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Microphone Access Needed'),
        content: Text(
          Platform.isIOS
              ? 'Please enable microphone access from Settings > Privacy > Microphone.'
              : 'Permission permanently denied. Please enable it in Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Utility
  // ---------------------------------------------------------------------------

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

// ===========================================================================
// Top-level helpers
// ===========================================================================

/// Replace {{1}}, {{2}} … placeholders with the values from [paramsJsonString].
String replaceTemplateParams(
  String templateBody,
  List<TemplateParam> params,
) {
  if (templateBody.isEmpty || params.isEmpty) {
    return templateBody;
  }

  try {
    for (final param in params) {
      final value = param.value?.trim() ?? '';
      final label = param.parameterKey?.trim() ?? '';

      if (label.isNotEmpty) {
        templateBody = templateBody.replaceAll(label, value);
      }
    }
  } catch (e) {
    debugPrint('replaceTemplateParams error: $e');
  }

  return templateBody;
}

// ---------------------------------------------------------------------------
// File picker bottom sheet
// ---------------------------------------------------------------------------

Future<void> _showFilePicker(BuildContext context) async {
  await showModalBottomSheet(
    context: context,
    backgroundColor: AppColor.navBarIconColor,
    builder: (_) => Wrap(
      children: [
        ListTile(
          leading: const Icon(Icons.photo_library, color: Colors.white),
          title: const Text('Choose from Gallery',
              style: TextStyle(color: Colors.white)),
          onTap: () => _pickFromGallery(context),
        ),
        ListTile(
          leading: const Icon(Icons.camera_alt, color: Colors.white),
          title: const Text('Take a Photo',
              style: TextStyle(color: Colors.white)),
          onTap: () => _pickFromCamera(context),
        ),
      ],
    ),
  );
}

// Keep legacy name for calls from template sheet that still use old signature:
void showPicker(BuildContext context) => _showFilePicker(context);

Future<void> _pickFromGallery(BuildContext context) async {
  Navigator.pop(context);
  final result = await FilePicker.platform.pickFiles(
    allowMultiple: false,
    type: FileType.custom,
    allowedExtensions: [
      'jpg', 'jpeg', 'png', 'gif',
      'pdf', 'html', 'txt', 'doc', 'docx',
      'ppt', 'pptx', 'xls', 'xlsx',
      'mp4', 'mov', 'avi', 'mkv',
      'csv', 'rtf', 'odt', 'zip', 'rar',
    ],
  );
  if (result != null) {
    Provider.of<ChatMessageController>(context, listen: false)
        .setSelectedFile(File(result.files.first.path!));
  }
}

Future<void> _pickFromCamera(BuildContext context) async {
  Navigator.pop(context);
  final picked = await ImagePicker().pickImage(
    source: ImageSource.camera,
    imageQuality: 80,
  );
  if (picked != null) {
    Provider.of<ChatMessageController>(context, listen: false)
        .setSelectedFile(File(picked.path));
  }
}

// ---------------------------------------------------------------------------
// Template bottom sheets
// ---------------------------------------------------------------------------

void showTemplateBottomSheet(BuildContext context, {bool isFromCamp = false}) {
  showCommonBottomSheet(
    context: context,
    title: 'Category And Template',
    col: Consumer<TemplateController>(
      builder: (context, tempc, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomDropdown(
            items: const ['ALL', 'UTILITY', 'MARKETING'],
            selectedValue: tempc.selectedTempCategory,
            onChanged: (val) async {
              if (val == null) return;
              tempc
                ..setSeletcedTempCate(val)
                ..setSelectedTempName('Select')
                ..setSelectedTemp(null);
              await tempc.getTemplateApiCall(category: val);
            },
          ),
          const SizedBox(height: 12),
          CustomDropdown(
            items: tempc.templateNames,
            selectedValue: tempc.selectedTempName,
            enabled: !tempc.getTempLoader,
            onChanged: (val) {
              if (val != null) tempc.setSelectedTempName(val);
            },
          ),
          const SizedBox(height: 20),
          InkWell(
            onTap: () {
              if (tempc.selectedTemplate == null) {
                EasyLoading.showToast('Select Template to continue');
                return;
              }
              Navigator.pop(context);
              Provider.of<SfFileUploadController>(context, listen: false)
                  .resetFileUpload();
              showReviewBottomSheet(context, fromCamp: isFromCamp);
            },
            child: Container(
              decoration: BoxDecoration(
                color: AppColor.navBarIconColor,
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: const Text('Review Template',
                  style: TextStyle(color: Colors.white)),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    ),
  );
}

// Keep old name for backward compat
void TemplatebottomSheetShow(BuildContext context, {bool isFromCamp = false}) =>
    showTemplateBottomSheet(context, isFromCamp: isFromCamp);

void showReviewBottomSheet(BuildContext context, {bool fromCamp = false}) {
  final tempc = Provider.of<TemplateController>(context, listen: false);
  final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);

  final placeholders = _getTemplatePlaceholderNames(tempc.selectedTemplate);
  tempc.setupControllersForPlaceholders(placeholders);
  chatCtrl.setSelectedFile(null);

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          bottom: true,
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 12,
              right: 12,
              top: 20,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.8,
              ),
              child: Material(
                color: Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
                child: Consumer2<TemplateController, ChatMessageController>(
                  builder: (context, tempc, chatCtrl, _) {
                    final tpl = tempc.selectedTemplate;
                    final headerType = tpl?.headerType ?? '';
                    final buttons = (tpl?.button?.isNotEmpty ?? false)
                        ? tpl!.getParsedButtons()
                        : <ButtonItem>[];

                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: Form(
                        key: _addTemplateFormKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header row
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Review Template',
                                    style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold)),
                                IconButton(
                                  icon: const Icon(Icons.cancel_outlined),
                                  onPressed: () {
                                    chatCtrl.setSelectedFile(null);
                                    Navigator.pop(context);
                                  },
                                ),
                              ],
                            ),
                            const Divider(),
                            if (tpl?.name != null)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Text(tpl!.name!,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 18)),
                              ),
                            // Placeholder fields
                            ...List.generate(tempc.textControllers.length, (i) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: TextFormField(
                                  controller: tempc.textControllers[i],
                                  cursorColor: AppColor.navBarIconColor,
                                  keyboardType: TextInputType.text,
                                  textInputAction: TextInputAction.next,
                                  decoration: InputDecoration(
                                    labelText:
                                        tempc.activePlaceholderNames.elementAt(i),
                                    border: const OutlineInputBorder(),
                                  ),
                                  validator: (v) =>
                                      (v?.isEmpty ?? true) ? 'All fields are required' : null,
                                ),
                              );
                            }),
                            // Template preview bubble
                            if (_hasTemplateContent(tpl, buttons))
                              Container(
                                margin:
                                    const EdgeInsets.symmetric(vertical: 10),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xffE3FFC9),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (['IMAGE', 'VIDEO', 'DOCUMENT']
                                        .contains(headerType))
                                      chatCtrl.selectedFile == null
                                          ? HeaderTypePreview(headerType: headerType)
                                          : buildHeaderPreviewWidget(
                                              file: chatCtrl.selectedFile!,
                                              type: headerType),
                                    if (tpl?.headerText?.isNotEmpty ?? false)
                                      Text(tpl!.headerText!),
                                    if (tpl?.body?.isNotEmpty ?? false)
                                      Text(tpl!.body!),
                                    if (tpl?.messageBody?.isNotEmpty ?? false)
                                      Text(tpl!.messageBody!),
                                    if (tpl?.footer?.isNotEmpty ?? false)
                                      Text(tpl!.footer!),
                                    if (buttons.isNotEmpty)
                                      ChatButtons(buttons: buttons),
                                    PickMediaButton(
                                      label: 'Pick $headerType',
                                      onTap: () =>
                                          pickMedia(context, headerType),
                                    ),
                                  ],
                                ),
                              ),
                            // Send button
                            Align(
                              alignment: Alignment.center,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColor.navBarIconColor,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: tempc.sendTempLoader
                                    ? null
                                    : () => _onSendTemplate(
                                        context, tempc, chatCtrl,
                                        headerType: headerType,
                                        fromCamp: fromCamp),
                                child: tempc.sendTempLoader
                                    ? const SizedBox(
                                        height: 18,
                                        width: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white))
                                    : const Text('Send Template',
                                        style: TextStyle(color: Colors.white)),
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

bool _hasTemplateContent(TemplateModel? tpl, List<ButtonItem> buttons) =>
    (tpl?.headerText?.isNotEmpty ?? false) ||
    (tpl?.body?.isNotEmpty ?? false) ||
    (tpl?.footer?.isNotEmpty ?? false) ||
    (tpl?.messageBody?.isNotEmpty ?? false) ||
    buttons.isNotEmpty;

Future<void> _onSendTemplate(
  BuildContext context,
  TemplateController tempc,
  ChatMessageController chatCtrl, {
  required String headerType,
  required bool fromCamp,
}) async {
  if (!_addTemplateFormKey.currentState!.validate()) return;
  if (['IMAGE', 'VIDEO', 'DOCUMENT'].contains(headerType) &&
      chatCtrl.selectedFile == null) {
    EasyLoading.showToast('Select $headerType to continue');
    return;
  }
  if (fromCamp) {
    tempc.resetTempParamList();
  } else {
    await sendChatTemp(context, tempc.textControllers);
  }
}

// ---------------------------------------------------------------------------
// Send chat template
// ---------------------------------------------------------------------------

Future<void> sendChatTemp(
    BuildContext context, List<TextEditingController> controllers) async {
  final tempc = Provider.of<TemplateController>(context, listen: false);
  final dbCtrl = Provider.of<DashBoardController>(context, listen: false);
  final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);
  final fileCtrl = Provider.of<SfFileUploadController>(context, listen: false);

  final tpl = tempc.selectedTemplate;
  final code = dbCtrl.selectedContactInfo?.countryCode ?? '91';
  final num = dbCtrl.selectedContactInfo?.whatsappNumber ?? '';
  final fullNumber = '$code$num';
  final category = tempc.selectedTempCategory ?? 'UTILITY';
  final params = controllers.map((c) => c.text.trim()).toList();

  fileCtrl.resetFileUpload();

  try {
    if (chatCtrl.selectedFile != null) {
      await fileCtrl.uploadFiledb(
          chatCtrl.selectedFile!, code, '', num,
          isFromTemplate: true);

      if (fileCtrl.fileDocId == null || fileCtrl.filePubUrl == null) {
        EasyLoading.showToast('File upload failed');
        return;
      }

      await tempc.sendTemplateApiCall(
        tempId: tpl?.templateId ?? '',
        usrNumber: fullNumber,
        params: params,
        docId: fileCtrl.fileDocId!,
        url: fileCtrl.filePubUrl!,
        mimetyp: fileCtrl.fileMimeType ?? '',
        category: category,
      );

      chatCtrl.setSelectedFile(null);
    } else {
      await tempc.sendTemplateApiCall(
        tempId: tpl?.templateId ?? '',
        usrNumber: fullNumber,
        params: params,
        category: category,
      );
    }

    if (context.mounted) Navigator.pop(context);
  } catch (e) {
    debugPrint('Error sending template: $e');
    EasyLoading.showToast('Failed to send template');
  }
}

// ---------------------------------------------------------------------------
// Media picker (for template header)
// ---------------------------------------------------------------------------

Future<void> pickMedia(BuildContext context, String type) async {
  final chatCtrl = Provider.of<ChatMessageController>(context, listen: false);

  if (type == 'IMAGE') {
    final picked = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null) {
      EasyLoading.showToast('Image Picked Successfully');
      chatCtrl.setSelectedFile(File(picked.path));
    }
  } else {
    final extensions = type == 'VIDEO'
        ? ['mp4', 'mov', 'avi', 'mkv', 'webm']
        : ['pdf', 'txt', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx', 'csv'];

    final result = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: extensions);

    if (result != null) {
      EasyLoading.showToast('$type Picked Successfully');
      chatCtrl.setSelectedFile(File(result.files.first.path!));
    }
  }
}

// ---------------------------------------------------------------------------
// Header preview widget
// ---------------------------------------------------------------------------

Widget buildHeaderPreviewWidget({required File file, required String type}) {
  switch (type) {
    case 'IMAGE':
      return Image.file(file, height: 80);
    case 'VIDEO':
      return Container(
        height: 80,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: Colors.black,
        ),
        child: const Center(
            child: Icon(Icons.play_arrow, color: Colors.white, size: 40)),
      );
    default: // DOCUMENT
      return Image.asset('assets/images/file.png', height: 80, width: 80);
  }
}

// ---------------------------------------------------------------------------
// Placeholder extraction
// ---------------------------------------------------------------------------

List<String> _getTemplatePlaceholderNames(TemplateModel? tpl) {
  if (tpl == null) return [];

  final regex = RegExp(r'\{\{(\d+)\}\}');
  final indexes = SplayTreeSet<int>();

  void collect(String? text) {
    if (text == null || text.isEmpty) return;
    for (final m in regex.allMatches(text)) {
      final i = int.tryParse(m.group(1) ?? '');
      if (i != null) indexes.add(i);
    }
  }

  collect(tpl.headerText);
  collect(tpl.body);
  collect(tpl.messageBody);
  collect(tpl.footer);

  for (final btn in tpl.getParsedButtons()) {
    collect(btn.label);
    collect(btn.value);
    collect(btn.textInput);
    collect(btn.url);
    collect(btn.template);
    collect(btn.action);
  }

  return indexes.map((i) => '{{$i}}').toList();
}