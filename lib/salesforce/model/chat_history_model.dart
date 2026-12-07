// ignore_for_file: avoid_print

import 'package:whatsapp/utils/text_sanitizer.dart';

class SfChatHistoryModel {
  static String? _safe(dynamic value) {
    if (value == null) return null;

    return TextSanitizer.sanitize(value.toString());
  }

  String? name;
  List<ButtonItem> button;
  List<TemplateParam> templateParams;
  String? templateBody;
  String? templateName;
  String? messageId;
  String? createdDate;
  String? contentType;
  String? attachmentUrl;
  String? messageType;
  String? message;
  String? templateId;
  String? id;
  String? publicUrl;
  String? deliveryStatus;
  String? errorMsg;
  String? campaignName;
  String? contextId;
  bool unread;

  SfChatHistoryModel({
    this.name,
    this.button = const [],
    this.templateParams = const [],
    this.templateBody,
    this.templateName,
    this.messageId,
    this.createdDate,
    this.contentType,
    this.attachmentUrl,
    this.messageType,
    this.message,
    this.templateId,
    this.id,
    this.publicUrl,
    this.deliveryStatus,
    this.errorMsg,
    this.campaignName,
    this.contextId,
    this.unread = false,
  });

  factory SfChatHistoryModel.fromJson(Map<String, dynamic> json) {
    return SfChatHistoryModel(
      name: _safe(json['Name']),

      button: _parseButtons(json['button']),

      templateParams: _parseTemplateParams(
        json['Template_Params__r.Params_value__c'],
      ),

      templateBody: _safe(json['Tempalate_Body']),
      templateName: _safe(json['Tempalate_Name']),
      messageId: _safe(json['Meta_Message_Id__c']),
      createdDate: _safe(json['CreatedDate']),
      contentType: _safe(json['Content_Type__c']),
      attachmentUrl: _safe(json['Attachment_URL__c']),
      messageType: _safe(json['Message_Type__c']),
      message: _safe(json['Message']),

      // API key contains a trailing space.
      templateId: _safe(
        json['templateId '] ?? json['templateId'],
      ),

      id: _safe(json['Id']),
      publicUrl: _safe(json['Public_Url__c']),
      deliveryStatus: _safe(json['Delivery_Status']),
      errorMsg: _safe(json['Error_Msg']),
      campaignName: _safe(json['WhatsApp_Campaign__r.Name']),
      contextId: _safe(json['Context_Id__c']),

      unread: _parseBool(json['unread']),
    );
  }

  static List<ButtonItem> _parseButtons(dynamic value) {
    if (value == null || value is! List) {
      return [];
    }

    try {
      return value
          .whereType<Map<String, dynamic>>()
          .map(ButtonItem.fromJson)
          .toList();
    } catch (e) {
      print('Error parsing buttons: $e');
      return [];
    }
  }

  static List<TemplateParam> _parseTemplateParams(dynamic value) {
    if (value == null || value is! List) {
      return [];
    }

    try {
      return value
          .whereType<Map<String, dynamic>>()
          .map(TemplateParam.fromJson)
          .toList();
    } catch (e) {
      print('Error parsing template params: $e');
      return [];
    }
  }

  static bool _parseBool(dynamic value) {
    if (value is bool) return value;

    return value?.toString().toLowerCase() == 'true';
  }
}

class TemplateParam {
  String? value;
  String? name;
  String? label;

  TemplateParam({
    this.value,
    this.name,
    this.label,
  });

  factory TemplateParam.fromJson(Map<String, dynamic> json) {
    return TemplateParam(
      value: TextSanitizer.sanitize(
        json['value']?.toString(),
      ),
      name: TextSanitizer.sanitize(
        json['name']?.toString(),
      ),
      label: TextSanitizer.sanitize(
        json['label']?.toString(),
      ),
    );
  }

  /// Returns either name or label.
  ///
  /// API is sending:
  /// "name": "{{1}}"
  ///
  /// or:
  /// "label": "{{1}}"
  String? get parameterKey {
    final key = name?.isNotEmpty == true ? name : label;

    return key;
  }
}

class ButtonItem {
  String? url;
  String? phone;
  String? action;
  String? value;
  String? textInput;
  String? template;
  String? label;

  ButtonItem({
    this.url,
    this.phone,
    this.value,
    this.action,
    this.textInput,
    this.template,
    this.label,
  });

  factory ButtonItem.fromJson(Map<String, dynamic> json) {
    return ButtonItem(
      url: TextSanitizer.sanitize(
        json['Url__c']?.toString(),
      ),
      phone: TextSanitizer.sanitize(
        json['Phone__c']?.toString(),
      ),
      value: TextSanitizer.sanitize(
        json['Value__c']?.toString(),
      ),
      action: TextSanitizer.sanitize(
        json['Action_c']?.toString(),
      ),
      textInput: TextSanitizer.sanitize(
        json['Text_Input__c']?.toString(),
      ),
      template: TextSanitizer.sanitize(
        json['WhatsApp_Template__c']?.toString(),
      ),
      label: TextSanitizer.sanitize(
        json['Label__c']?.toString(),
      ),
    );
  }
}