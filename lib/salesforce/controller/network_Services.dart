// ignore_for_file: avoid_print, file_names

import 'dart:convert';
import 'dart:developer';
import 'package:http/http.dart' as http;
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whatsapp/utils/app_constants.dart';
import 'package:whatsapp/utils/function_lib.dart';

class NetworkService {
  static Future<http.Response?> makeRequest({
    required String url,
    required String method,
    Map<String, String>? headers,
    Map<String, dynamic>? body,
    bool useAuth = true,
    bool sendToken = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final token = prefs.getString(SharedPrefsConstants.sfAccessToken) ?? "";

      Map<String, String> defaultHeaders = {
        'Content-Type': 'application/json',
        if (useAuth) 'Authorization': 'Bearer $token',
      };

      final fullHeaders = {
        ...defaultHeaders,
        if (headers != null) ...headers,
      };

      http.Response response;

      log("api url , body , header :::::  $url   $body  $fullHeaders");

      final uri = Uri.parse(url);
      final encodedBody = body != null ? jsonEncode(body) : null;

      switch (method.toUpperCase()) {
        case 'POST':
          response =
              await http.post(uri, headers: fullHeaders, body: encodedBody);
          break;
        case 'GET':
          response = await http.get(uri, headers: fullHeaders);
          break;
        case 'DELETE':
          response = await http.delete(uri, headers: fullHeaders);
          break;
        default:
          throw Exception('Unsupported HTTP method: $method');
      }
      print("response>>>>>>> >>>>>> >>>>>>> >>>>>.$uri  ${response.body} ${response.statusCode}");

      // Handle responsesz
      switch (response.statusCode) {
        case 200:
          log("=====================================================================================================================================================================================================================");
          log("api response ::  \nRequest - Method   $method   \nurl::  $url \nheader::   $token \nbody::  $body \nstatus code::  ${response.statusCode} \nResponse Body  ${response.body}   ");
          log("=====================================================================================================================================================================================================================");
          return response;

        case 400:
          log("\x1B[95m  =====================================================================================================================================================================================================================");
          log("\x1B[95m   api with status as 400 : \nRequest - Method  $method  \nApiurl  $url   $token \nBody  $body\nstatus code    ${response.statusCode}\n  body ${response.body}  ");
          log(" \x1B[95m  =====================================================================================================================================================================================================================");
          // EasyLoading.showToast("Something went wrong: ${response.body}");
          break;

        case 401:
          log("🔐 Unauthorized. Attempting token refresh...");
          bool refreshed = await getSfRefreshTokenApiApiCall();
          if (refreshed) {
            // Retry the original request with new token
            return await makeRequest(
              url: url,
              method: method,
              headers: headers,
              body: body,
              useAuth: useAuth,
            );
          } else {
            log("❌ Token refresh failed. Logging out...");
            EasyLoading.showToast("Session expired. Please log in again.");
            // Clear tokens and logout
            final prefs = await SharedPreferences.getInstance();
            await prefs.remove(SharedPrefsConstants.sfAccessToken);
            await prefs.remove(SharedPrefsConstants.sfRefreshToken);
            // You might want to navigate to login screen here
          }
          break;

        // case 500:
        //   log("\x1B[95m   =====================================================================================================================================================================================================================");
        //   log("\x1B[95m ⚠️ Server error :$method $token  $url  $body    ${response.statusCode}]: ${response.body}  ");
        //   log("\x1B[95m  ====================================================================================================================================================================================================================="); // EasyLoading.showToast("Something went wrong: ${response.body}");
        //   break;

        // default:
        //   log(" \x1B[95m  =====================================================================================================================================================================================================================");
        //   log(" \x1B[95m  Unhandled status [  $url  $body    ${response.statusCode}]: ${response.body}");
        //   log(" \x1B[95m  =====================================================================================================================================================================================================================");
        //   break;
        case 401:
          log("🔐 Unauthorized. Attempting token refresh...");
          bool refreshed = await getSfRefreshTokenApiApiCall();
          if (refreshed) {
            final prefs = await SharedPreferences.getInstance();
            final newToken =
                prefs.getString(SharedPrefsConstants.sfAccessToken) ?? "";

            final updatedHeaders = {
              ...?headers,
              'Authorization': 'Bearer $newToken',
            };

            return await makeRequest(
              url: url,
              method: method,
              headers: updatedHeaders,
              body: body,
              useAuth: false,
            );
          } else {
            EasyLoading.showToast("Session expired. Please log in again.");
          }
          break;
      }
    } catch (e) {
      log("❌ $url  Network error: $e");
    }

    return null;
  }

//   static Future<bool> getSfRefreshTokenApiApiCall() async {
//     final prefs = await SharedPreferences.getInstance();
//     final env = await prefs.getString(SharedPrefsConstants.sfEnv);
//     final refreshToken =
//         prefs.getString(SharedPrefsConstants.sfRefreshToken) ?? "";

//     print("refreshToken::::::    $refreshToken");

//     Map<String, String> body = {
//       "grant_type": "refresh_token",
//       "client_id":
//           "3MVG9dAEux2v1sLvMShd1QqukhBR6uzZfjJuCm2Jind0stiCXF_X4sJrrVuyO9mz6e2efAESPs532ydpDE_nZ",
//       "client_secret":
//           "195E44ED6BAFD4F6F5CB20343F7FFC169616D9C417B3C51089B00F6487E0F459",
//       "refresh_token": refreshToken,
//       "redirect_uri": env == 'Test'
//           ? "https://test.salesforce.com/services/oauth2/success"
//           : "https://login.salesforce.com/services/oauth2/success",
//     };
//     try {
//       log("refresh token req body:::    $body");
//       final encodedBody = Uri(queryParameters: body).query;

//       String url =
//           env == 'Test' ? AppConstants.getTestToken : AppConstants.getToken;
//       // ?  await AppUtils.getSFUrl(AppConstants.getTestToken)
//       // : await AppUtils.getSFUrl(AppConstants.getToken);

//       print("url:::  refresh token:: $url");

//       final response = await http.post(
//         Uri.parse(url),
//         headers: {"Content-Type": "application/x-www-form-urlencoded"},
//         body: encodedBody,
//       );

//       log("refresh token response body:::    $response");

//       if (response.statusCode == 200) {
//         final parsedJson = jsonDecode(response.body);
//         print("parsedJson:: refresh token:::::   $parsedJson");
//         final accessToken = parsedJson["access_token"] ?? "";
//         final refreshToken = parsedJson['refresh_token'] ?? "";

//         if (accessToken.isNotEmpty) {
//           final prefs = await SharedPreferences.getInstance();
//           await prefs.setString(
//               SharedPrefsConstants.sfAccessToken, accessToken);

//           await prefs.setString(
//               SharedPrefsConstants.sfRefreshToken, refreshToken);
//           log("refresh Access token stored successfully.");
//         }
//         return true;
//       } else {
//         log("refresh Token fetch failed [${response.statusCode}]: ${response.body}");
//         return false;
//       }
//     } catch (e) {
//       log("Error in refresh getSfAccessTokenApiApiCall: $e");
//       return false;
//     }
//   }
// }

  static Future<bool> getSfRefreshTokenApiApiCall() async {
    debug("Working refresh api function");

    final prefs = await SharedPreferences.getInstance();

    print("All Keys ::: ${prefs.getKeys()}");

    final env = prefs.getString(SharedPrefsConstants.sfEnv) ?? "Prod";
    final refreshToken =
        prefs.getString(SharedPrefsConstants.sfRefreshToken) ?? "";

    print("Env ::: $env");
    print("RefreshToken ::: $refreshToken");

    final loginType =
        prefs.getString(SharedPrefsConstants.sfLoginType) ?? "WatConnect";

    final clientId = loginType == "WatConnect"
        ? "3MVG9dAEux2v1sLvMShd1QqukhBR6uzZfjJuCm2Jind0stiCXF_X4sJrrVuyO9mz6e2efAESPs532ydpDE_nZ"
        : "3MVG9dAEux2v1sLu9_ht_e8ED9vCM5br3PAMdEIJiJ4BmAN5eKQ7aSvd0wZGn3gq3KQy1Z3aDIf8xQUGDTXcc";

    final clientSecret = loginType == "WatConnect"
        ? "195E44ED6BAFD4F6F5CB20343F7FFC169616D9C417B3C51089B00F6487E0F459"
        : "F105FEAA63B821AE7F6C6E7004E7BFA5206212864DD18B3C65F5610626BFFB06";

    try {
      log("Refreshing access token...");

      final response = await http.post(
        Uri.parse(
            env == 'Test' ? AppConstants.getTestToken : AppConstants.getToken),
        headers: {"Content-Type": "application/x-www-form-urlencoded"},
        body: {
          "grant_type": "refresh_token",
          "client_id": clientId,
          "client_secret": clientSecret,
          "refresh_token": refreshToken,
        },
      );

      log("Refresh response status: ${response.statusCode}");
      log("Refresh response body: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        final accessToken = data["access_token"] ?? "";
        final instanceUrl = data["instance_url"] ?? "";

        if (accessToken.isNotEmpty) {
          await prefs.setString(
              SharedPrefsConstants.sfAccessToken, accessToken);

          if (instanceUrl.isNotEmpty) {
            await prefs.setString(
                SharedPrefsConstants.sfInstanceurl, instanceUrl);
          }

          log("Access token refreshed successfully");

          return true;
        }
      } else {
        log("Refresh failed: ${response.body}");
      }
    } catch (e) {
      log("Refresh token error: $e");
    }

    return false;
  }

  /// Logout function - revokes all tokens and clears cache
  static Future<void> logout() async {
    print("logoutttttttttttttttt");
    try {
      final prefs = await SharedPreferences.getInstance();

      final accessToken =
          prefs.getString(SharedPrefsConstants.sfAccessToken) ?? "";
      final env = prefs.getString(SharedPrefsConstants.sfEnv) ?? "Prod";
      final instanceUrl =
          prefs.getString(SharedPrefsConstants.sfInstanceurl) ?? "";

      log("🚀 Starting logout process...");

      // Revoke access token via Salesforce API
      if (accessToken.isNotEmpty && instanceUrl.isNotEmpty) {
        try {
          final revokeUrl = '$instanceUrl/services/oauth2/revoke';

          log("Revoking token at: $revokeUrl");

          final response = await http.post(
            Uri.parse(revokeUrl),
            headers: {"Content-Type": "application/x-www-form-urlencoded"},
            body: {"token": accessToken},
          );

          log("Revoke response status: ${response.statusCode}");
          log("Revoke response body: ${response.body}");
        } catch (e) {
          log("Error revoking token: $e");
        }
      }

      // Clear all cached data and tokens
      log("🧹 Clearing all cache and tokens...");

      await prefs.remove(SharedPrefsConstants.sfAccessToken);
      await prefs.remove(SharedPrefsConstants.sfRefreshToken);
      await prefs.remove(SharedPrefsConstants.sfInstanceurl);
      await prefs.remove(SharedPrefsConstants.sfEnv);
      await prefs.remove(SharedPrefsConstants.sfLoginType);
      // await prefs.remove(SharedPrefsConstants.userId);

      log("✅ Logout successful. All tokens and cache cleared.");
    } catch (e) {
      log("❌ Logout error: $e");
    }
  }
}
