// ignore_for_file: avoid_print, unnecessary_string_interpolations

import 'dart:convert';
import 'dart:developer';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whatsapp/salesforce/controller/network_Services.dart';
import 'package:whatsapp/salesforce/model/config_unread_count_model.dart';
import 'package:whatsapp/salesforce/model/drawer_list_item_model.dart';
import 'package:whatsapp/salesforce/model/drawer_model.dart';
import 'package:whatsapp/salesforce/model/sf_profile_model.dart';
import 'package:whatsapp/salesforce/model/sf_report_models.dart';
import 'package:whatsapp/salesforce/screens/sf_home_screen.dart';
import 'package:whatsapp/utils/app_constants.dart';
import 'package:whatsapp/utils/app_utils.dart';

class DashBoardController extends ChangeNotifier {
  List<SfDrawerModel> drawerItems = [];

  SfDrawerModel? selectedDawerModel;
  setSelectedDrawerItem(val) {
    selectedDawerModel = val;
    notify();
  }

  List<SfDrawerItemModel> drawerListItems = [];
  List<SfDrawerItemModel> pinnedConfigItems = [];

  List<SfDrawerItemModel> tempDrawerListItems = [];

  List<SfConfigUnreadCountModel> configUnreadCountList = [];
  List<SfConfigUnreadCountModel> tempConfigUnreadCountList = [];

  Future<void> notify() async {
    await Future.delayed(Duration.zero);
    notifyListeners();
  }

  bool fromSalesForce = false;

  setLoginType(bool from) async {
    final prefs = await SharedPreferences.getInstance();
    prefs.setBool("fromSalesForce", fromSalesForce);
    fromSalesForce = from;

    notify();
  }

  List<SalesData> sfCampaignData = [];
  List<Templatedata> sfTemplatedata = [];

  Future<void> drawerApiCall() async {
    // var url = AppConstants.getDrawerItemsApi;

    String url = await AppUtils.getSFUrl("${AppConstants.getDrawerItemsApi}");

    final response = await NetworkService.makeRequest(
      url: url,
      method: 'GET',
    );
    if (response != null && response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      drawerItems = data.map((e) => SfDrawerModel.fromJson(e)).toList();
      print(
          "drawerr item list in salesfore:::::::::::::::    ${drawerItems.length}");
      if (drawerItems.isNotEmpty) {
        print(
            "drawerItems.first.configName:::  ${drawerItems.first.sObjectName}");
        setSelectedTitle(drawerItems.first.sObjectName ?? "");
      }
      print("drawerItems:::: $drawerItems");
    } else {
      drawerItems = [];
    }
    notify();
  }

  bool configListLoader = false;

  setConfigListLoader(bool val) {
    configListLoader = val;
    notify();
  }

  String selectedTitle = "";
  setSelectedTitle(String val) {
    selectedTitle = val;
    notify();
  }

  SfDrawerItemModel? selectedContactInfo;

  SfDrawerItemModel? selectedPinnedInfo;

  setSelectedPinnedInfo(info) {
    selectedPinnedInfo = info;
    notify();
  }

  setSelectedContaactInfo(info) {
    selectedContactInfo = info;
    notify();
  }

  //getDrawerItemsApi

  Future<void> drawerListApiCall(
      {String type = "Lead", bool showLoading = true}) async {
    drawerListUnreadCountApiCall(type: type);
    if (showLoading) {
      setConfigListLoader(true);
    }

    String url =
        await AppUtils.getSFUrl("${AppConstants.sfGetDrawerList}$type");
    // var url = "${AppConstants.sfGetDrawerList}$type";
    final response = await NetworkService.makeRequest(
      url: url,
      method: 'GET',
    );
    if (response != null && response.statusCode == 200) {
      var res = jsonDecode(response.body);
      List temp = res['data'];
      drawerListItems = temp.map((e) => SfDrawerItemModel.fromJson(e)).toList();
      pinnedConfigItems.clear();
      pinnedConfigItems
        ..clear
        ..addAll(
          drawerListItems.where((item) => item.isPinned == true),
        );

      // pinnedConfigItems = drawerListItems
      //     .where((e) => e.isPinned == true)
      //     .map((e) => SfDrawerItemModel.fromJson(e))
      //     .toList();

      tempDrawerListItems = drawerListItems;
      notify();
    }
    setConfigListLoader(false);
  }

  Future<void> drawerListUnreadCountApiCall({String type = "Lead"}) async {
    // if (showLoading) {
    //   setConfigListLoader(true);
    // }
    final prefs = await SharedPreferences.getInstance();
    final busNum = prefs.getString(SharedPrefsConstants.sfBusinessNumber) ?? "";
    // var url =
    //     "${AppConstants.sfGetDrawerUnreadList}$type&businessnumber=$busNum&recordlimit=50";
    String url = await AppUtils.getSFUrl(
        "${AppConstants.sfGetDrawerUnreadList}$type&businessnumber=$busNum&recordlimit=50");

    final response = await NetworkService.makeRequest(
      url: url,
      method: 'GET',
    );
    if (response != null && response.statusCode == 200) {
      // var res = jsonDecode(response.body);
      List temp = jsonDecode(response.body);
      configUnreadCountList =
          temp.map((e) => SfConfigUnreadCountModel.fromJson(e)).toList();
      tempConfigUnreadCountList = configUnreadCountList;
      notify();
    }
    setConfigListLoader(false);
  }

  void filterRecs(String value) {
    if (value.isEmpty) {
      drawerListItems = tempDrawerListItems;
    } else {
      drawerListItems = tempDrawerListItems.where((e) {
        return e.name!.toLowerCase().contains(value.toLowerCase()) ||
            e.whatsappNumber!.contains(value);
      }).toList();
    }
    notify();
  }

  SfProfileModel? sfUserData;

  Future<void> getProfileApiCall() async {
    // var url = AppConstants.sfGetProfile;

    String url = await AppUtils.getSFUrl("${AppConstants.sfGetProfile}");

    final response = await NetworkService.makeRequest(
      url: url,
      method: 'GET',
    );
    if (response != null && response.statusCode == 200) {
      sfUserData = SfProfileModel.fromJson(jsonDecode(response.body));
      // sfDeviceTokenApiCall(sfUserData?.userId ?? "");
      notify();
      log("Fetched ${sfUserData?.name ?? ""}  get sfGetProfile .");
    }
    notify();
  }

  bool recentChatListLoader = false;

  setRecentChatListLoader(bool val) {
    recentChatListLoader = val;
    notify();
  }

  List<SfDrawerItemModel> sfRecentChatList = [];
  List<SfDrawerItemModel> sfPinnedRecentChatList = [];
  List<SfDrawerItemModel> tempsfRecentChatList = [];

  Future<void> recentChatListApiCall({bool showLoading = true}) async {
    if (showLoading) {
      setRecentChatListLoader(true);
    }
    final prefs = await SharedPreferences.getInstance();
    final busNum = prefs.getString(SharedPrefsConstants.sfBusinessNumber) ?? "";
    // String apiUrl =
    //     "${AppConstants.sfRecentChat}?businessnumber=$busNum&recordlimit=5000&objectname=$selectedTitle";
    String url = await AppUtils.getSFUrl(
        "${AppConstants.sfRecentChat}?businessnumber=$busNum&recordlimit=5000&objectname=$selectedTitle");

    final response = await NetworkService.makeRequest(
      url: url,
      method: 'GET',
    );
    if (response != null && response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      sfRecentChatList
        ..clear()
        ..addAll((data
              ..sort((a, b) {
                final bool aPinned = a['isPinned'] ?? false;
                final bool bPinned = b['isPinned'] ?? false;
                
                // Pinned items always come first
                if (aPinned && !bPinned) return -1;
                if (!aPinned && bPinned) return 1;
                
                // For items with same pinned status, sort by lastMessageTime
                final at = a['lastMessageTime'];
                final bt = b['lastMessageTime'];

                // Nulls go to the end
                if (at == null && bt == null) return 0;
                if (at == null) return 1;
                if (bt == null) return -1;

                // Descending order (newest first)
                return bt.compareTo(at);
              }))
            .map((e) => SfDrawerItemModel.fromJson(e)));

      tempsfRecentChatList = sfRecentChatList;
      sfPinnedRecentChatList.clear();
      sfPinnedRecentChatList
        ..clear
        ..addAll(
          sfRecentChatList.where((item) => item.isPinned == true),
        );
    }
    notify();
    setRecentChatListLoader(false);
  }

  Future<void> resentUnreadCountApiCall(String custNum,
      {bool isFromChat = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final busNum = prefs.getString(SharedPrefsConstants.sfBusinessNumber) ?? "";
    // String apiUrl = AppConstants.sfRecentChat;

    String url = await AppUtils.getSFUrl("${AppConstants.sfRecentChat}");

    Map<String, dynamic> body = {
      "Business Number": busNum,
      "Customer Number": custNum
    };
    final response = await NetworkService.makeRequest(
      url: url,
      body: body,
      method: 'POST',
    );
    if (response != null && response.statusCode == 200) {
      if (isFromChat) {
        recentChatListApiCall();
      } else {
        sfNotificationHistoryApiCall();
      }
    }
    notify();
  }

  TemplateStatsModel? tempStatus;
  CampaignStatsModel? campStatus;
  String totalLead = "";
  String totalCamp = "";

  Future<void> getDasBoardReportApiCall() async {
    final prefs = await SharedPreferences.getInstance();
    final busNum = prefs.getString(SharedPrefsConstants.sfBusinessNumber) ?? "";
    // String apiUrl = "${AppConstants.sfDashBoardReport}businessnumber=$busNum";

    String url = await AppUtils.getSFUrl(
        "${AppConstants.sfDashBoardReport}businessnumber=$busNum");
    final response = await NetworkService.makeRequest(
      url: url,
      method: 'GET',
    );
    if (response != null && response.statusCode == 200) {
      var reportList = jsonDecode(response.body);

      print(
          "reportList  $reportList['Total Records'].toString():::::: ${reportList[2]['Total Records'].toString()}");

      tempStatus = TemplateStatsModel.fromJson(reportList[0]);

      campStatus = CampaignStatsModel.fromJson(reportList[1]);
      var campCount = campStatus!.completed! +
          campStatus!.inProgress! +
          campStatus!.pending!;

      totalCamp = campCount.toString();
      totalLead = reportList[2]['Total Records'].toString();
      getSfCampWidgets();
      getSfTemplateData();
    }
    notify();
  }

  void getSfCampWidgets() {
    sfCampaignData.clear();
    sfCampaignData.add(SalesData("Pending", campStatus?.pending ?? 0));
    sfCampaignData.add(SalesData("In Progress", campStatus?.inProgress ?? 0));
    sfCampaignData.add(SalesData("Completed", campStatus?.completed ?? 0));
    notify();
  }

  void getSfTemplateData() {
    sfTemplatedata.clear();
    sfTemplatedata.add(Templatedata("Pending", tempStatus?.pending ?? 0));
    sfTemplatedata.add(Templatedata("In Progress", tempStatus?.pending ?? 0));
    sfTemplatedata.add(Templatedata("Approved", tempStatus?.approved ?? 0));
    notify();
  }

  String sfFcm = "";
  setSfFcmToken(String tokn) {
    sfFcm = tokn;
    print("setting the firebase fcm in salesforece:::::::::::::::::::  $sfFcm");
    notify();
  }

  String sfDeviceTokn = "";
  setSfDeviceToken(String devTokn) {
    sfDeviceTokn = devTokn;

    print("setting the device id in salesforece::::::::::::::: $sfDeviceTokn");

    notify();
  }

  Future<void> sfDeviceTokenApiCall(String usrId) async {
    // String apiUrl = "${AppConstants.sfDeviceToken}";

    String url = await AppUtils.getSFUrl("${AppConstants.sfDeviceToken}");

    FirebaseMessaging messaging = FirebaseMessaging.instance;
    String? fcmtoken = await messaging.getToken();
    Map<String, dynamic> body = {
      "userId": usrId,
      "deviceId": sfDeviceTokn,
      "fcmToken": fcmtoken
    };
    final response = await NetworkService.makeRequest(
      url: url,
      body: body,
      method: 'POST',
    );
    if (response != null && response.statusCode == 200) {}
    notify();
  }

  bool sfNotificationListLoader = false;

  setSfNotificationListLoader(bool val) {
    sfNotificationListLoader = val;
    notify();
  }

  List<SfDrawerItemModel> sfNoticationList = [];
  List<SfDrawerItemModel> tempSfNotificationList = [];

  Future<void> sfNotificationHistoryApiCall() async {
    setSfNotificationListLoader(true);
    final prefs = await SharedPreferences.getInstance();
    final busNum = prefs.getString(SharedPrefsConstants.sfBusinessNumber) ?? "";
    // String apiUrl =
    //     "${AppConstants.sfNotificationHistory}?businessnumber=$busNum";

    String url = await AppUtils.getSFUrl(
        "${AppConstants.sfNotificationHistory}?businessnumber=$busNum");

    final response = await NetworkService.makeRequest(
      url: url,
      method: 'GET',
    );
    if (response != null && response.statusCode == 200) {
      final List<dynamic> data =
          response.body.isEmpty ? [] : jsonDecode(response.body) ?? [];
      sfNoticationList
        ..clear()
        ..addAll(data.map((e) => SfDrawerItemModel.fromJson(e)));
      tempSfNotificationList = sfNoticationList;
    }
    setSfNotificationListLoader(false);
    notify();
  }

  List<String> configStatusList = [];
  setConfigStatusList(List<String> selConfigStatus) {
    configStatusList = selConfigStatus;
    notify();
  }

  removeFromConfigStatusList(String configStatus) {
    configStatusList.remove(configStatus);
    notify();
  }

  resetConfigStatusList() {
    configStatusList.clear();
    notify();
  }

  filterConfig() {
    if (configStatusList.isEmpty || configStatusList.contains('All')) {
      drawerListItems = tempDrawerListItems;
    } else {
      drawerListItems = tempDrawerListItems.where((e) {
        return configStatusList.contains(e.status);
      }).toList();
    }
    notify();
  }

  Future<void> pinUnPinApiCall({bool isFromRecentChat = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final busNum = prefs.getString(SharedPrefsConstants.sfBusinessNumber) ?? "";
      
      // Use the correct Salesforce pin chat API
      String url = await AppUtils.getSFUrl(AppConstants.sfPinChat);
      
      print("selectedPinnedInfo name :::    ${selectedPinnedInfo?.name}");
      print("selectedPinnedInfo id :::    ${selectedPinnedInfo?.id}");
      print("selectedPinnedInfo isPinned :::    ${selectedPinnedInfo?.isPinned}");
      
      // Determine the action (pin or unpin)
      final currentPinStatus = selectedPinnedInfo?.isPinned ?? false;
      final newPinStatus = !currentPinStatus;
      final action = newPinStatus ? "pin" : "unpin";
      
      Map<String, dynamic> body = {
        "action": action,
        "parentId": selectedPinnedInfo?.id,
      };
      
      print("Pin/Unpin API call: $url");
      print("Pin/Unpin body: $body");
      
      final response = await NetworkService.makeRequest(
        url: url,
        method: 'POST',
        body: body,
      );
      
      if (response != null && response.statusCode == 200) {
        // Update local state
        if (selectedPinnedInfo != null) {
          selectedPinnedInfo!.isPinned = newPinStatus;
        }
        
        // Clear the selected info
        setSelectedPinnedInfo(null);
        
        // Refresh the appropriate list
        if (isFromRecentChat) {
          print("Auto-refreshing recent chat list after pin/unpin");
          await recentChatListApiCall(showLoading: false);
        } else {
          print("Auto-refreshing drawer list after pin/unpin");
          await drawerListApiCall(
              showLoading: false,
              type: selectedDawerModel?.sObjectName ?? "Lead");
        }
        
        // Show success message
        EasyLoading.showToast(
          newPinStatus ? "Chat pinned successfully" : "Chat unpinned successfully"
        );
      } else {
        setSelectedPinnedInfo(null);
        EasyLoading.showToast("Failed to ${newPinStatus ? 'pin' : 'unpin'} chat");
        print("Pin/Unpin API failed: ${response?.statusCode} - ${response?.body}");
      }
    } catch (e) {
      EasyLoading.showToast("Error occurred while ${selectedPinnedInfo?.isPinned == true ? 'unpinning' : 'pinning'} chat");
      print("Pin/Unpin error: $e");
    }
    notify();
  }








Future<dynamic> sendMessage(Map<String, dynamic> body) async {
  try {
   

     final prefs = await SharedPreferences.getInstance();
    final phoneNumber = prefs.getString('sfBusinessNumber')??"";
    String url = AppUtils.getUrl('${AppConstants.Messagesendmeta}=$phoneNumber');


    final token = prefs.getString(SharedPrefsConstants.sfNodeToken) ?? "";

    final response = await http.post(
      Uri.parse(url),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode(body),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
        print("API Success: $data");
       return data;
    

    } else {
      print("API Failed: ${response.statusCode}");
      print("Response: ${response.body}");

      // handle error
    }

    notify();
  } catch (e) {
    print("API Exception: $e");
    notify();
  }
}


Future<void> requestCallPermission(Map<String, dynamic> body) async {
  try {
    String url = await AppUtils.getSFUrl(
      "${AppConstants.Messagesendmobile}",
    );

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(SharedPrefsConstants.sfNodeToken) ?? "";

    final response = await http.post(
      Uri.parse(url),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode(body),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);

      print("API Success: $data");

    } else {
      print("API Failed: ${response.statusCode}");
      print("Response: ${response.body}");

      // handle error
    }

    notify();
  } catch (e) {
    print("API Exception: $e");
    notify();
  }
}


}
