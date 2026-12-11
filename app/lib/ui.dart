import 'dart:ui' show PlatformDispatcher;

import 'ph.dart';
import 'api.dart';
import 'photo_gallery.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const brandRed = Color(0xFFB3122B);
const brandBlue = Color(0xFF003893);

/// v4 motion: 150 ms ease-out micro-transitions (matches Instagram/Snapchat
/// measured web cadence), 250 ms for sheets and nav morphs.
const kMotionMicro = Duration(milliseconds: 150);
const kMotionSheet = Duration(milliseconds: 250);
const kCurveMicro = Curves.easeOut;

String ago(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return t_('now');
  if (d.inMinutes < 60) return n_('${d.inMinutes}m');
  if (d.inHours < 24) return n_('${d.inHours}h');
  if (d.inDays < 7) return n_('${d.inDays}d');
  return n_('${t.day}/${t.month}/${t.year}');
}

String failureMessage(Object error, {String fallback = 'Something went wrong. Check the current state before trying again.'}) {
  if (error is String) return error;
  if (error is ApiError) return error.message;
  if (error is StateError) {
    const allowed = {
      'This draft changed. Reopen the saved copy before deleting it.',
      'This saved draft was removed. Open a new post to save another.',
      'This draft changed in another editor. Reopen the saved copy before saving again.',
      'Eight drafts are saved. Delete one before saving another.',
      'This media draft changed. Reopen the saved copy.',
      'This media draft changed. Reopen before deleting.',
      'Check the earlier upload before changing this saved draft.',
      'Eight media drafts are saved. Delete one before saving another.',
      'Each saved file must be at most 25 MB',
      'This file type cannot be saved as a draft',
      'Local media draft storage is full. Delete a saved draft first.',
      'Media draft key is unavailable. Nothing was replaced.',
      'Saved media is missing or changed. Nothing was posted.',
    };
    if (allowed.contains(error.message)) return error.message.toString();
    if (const {'Unsafe media storage', 'Unsafe draft path', 'Saved media could not be verified'}.contains(error.message)) {
      return 'Saved media could not be verified. Nothing was posted.';
    }
  }
  return fallback;
}

void showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Semantics(liveRegion: true, child: Text(t_(failureMessage(e))))));
}

/// Runs a pick only for its current route. Cancellation, disposal or a covered
/// completion returns null. Permission failures are explained on the owner;
/// other failures reach the caller only while that owner is still current.
Future<T?> guardPick<T>(BuildContext context, Future<T?> Function() pick) async {
  if (!context.mounted) return null;
  final route = ModalRoute.of(context);
  bool ownsRoute() => context.mounted && (route == null || route.isCurrent);
  if (!ownsRoute()) return null;
  try {
    final result = await pick();
    return ownsRoute() ? result : null;
  } on PlatformException catch (e) {
    final c = e.code.toLowerCase();
    if (context.mounted && ownsRoute()) {
      showInfo(
        context,
        c.contains('camera_access') ? t_('Camera access is off. Turn it on in Settings to take photos or videos.')
            : c.contains('photo_access') ? t_('Photo access is off. Turn it on in Settings to choose photos or videos.')
            : t_('Could not open the camera or photos. Try again.'),
      );
    }
    return null;
  } catch (_) {
    if (!ownsRoute()) return null;
    rethrow;
  }
}

void showInfo(BuildContext context, String m) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));
}

/// App wide settings: theme and language. Saved on the device.
class AppPrefs extends ChangeNotifier {
  ThemeMode mode = ThemeMode.dark;
  String lang = 'en';
  bool seenOnboarding = true;
  bool ready = false;
  bool modeSaveFailed = false;
  bool languageSaveFailed = false;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final nextMode = switch (p.getString('theme')) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    // First launch with no saved choice follows the device language, so a
    // Nepali phone opens in Nepali instead of English.
    final nextLang = p.getString('lang') ?? (PlatformDispatcher.instance.locale.languageCode == 'ne' ? 'ne' : 'en');
    final nextOnboarding = p.getBool('onboarded') ?? false;
    // Publish a complete snapshot only after every field was read successfully.
    mode = nextMode;
    lang = nextLang;
    seenOnboarding = nextOnboarding;
    modeSaveFailed = false;
    languageSaveFailed = false;
    ready = true;
    notifyListeners();
  }

  Future<void> setMode(ThemeMode m) async {
    mode = m;
    modeSaveFailed = false;
    notifyListeners();
    SharedPreferences? p;
    try {
      p = await SharedPreferences.getInstance();
      final saved = await p.setString('theme', m == ThemeMode.dark ? 'dark' : m == ThemeMode.light ? 'light' : 'system');
      if (!saved) throw StateError('Theme preference was not saved');
    } catch (_) {
      // Keep the current preview, but never publish failed writes as saved state.
      modeSaveFailed = true;
      notifyListeners();
      await p?.reload();
      rethrow;
    }
  }

  Future<void> setLang(String l) async {
    lang = l;
    languageSaveFailed = false;
    notifyListeners();
    SharedPreferences? p;
    try {
      p = await SharedPreferences.getInstance();
      final saved = await p.setString('lang', l);
      if (!saved) throw StateError('Language preference was not saved');
    } catch (_) {
      languageSaveFailed = true;
      notifyListeners();
      await p?.reload();
      rethrow;
    }
  }

  Future<void> finishOnboarding() async {
    final p = await SharedPreferences.getInstance();
    try {
      final saved = await p.setBool('onboarded', true);
      if (!saved) throw StateError('Onboarding preference was not saved');
    } catch (_) {
      // Both a rejection and an exception can leave the cache ahead of storage.
      await p.reload();
      rethrow;
    }
    seenOnboarding = true;
    notifyListeners();
  }
}

final prefs = AppPrefs();

const _ne = <String, String>{
  'Say something': 'केही भन्नुहोस्',
  'Could not save your welcome choice. Try again.': 'स्वागत पृष्ठको छनोट सुरक्षित गर्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Device access': 'डिभाइस पहुँच',
  'Allowed': 'अनुमति छ',
  'Not allowed': 'अनुमति छैन',
  'Not requested': 'अनुमति मागिएको छैन',
  'Restricted by device': 'डिभाइसले सीमित गरेको छ',
  'Selected items only': 'छानिएका सामग्री मात्र',
  'Status unavailable': 'स्थिति उपलब्ध छैन',
  'Microphone': 'माइक्रोफोन',
  'Photos and videos': 'तस्बिर र भिडियोहरू',
  'Check again': 'फेरि जाँच्नुहोस्',
  'Device access could not be checked. Try again.': 'डिभाइस पहुँच जाँच्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Device settings could not be opened. Try again.': 'डिभाइस सेटिङ खोल्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Change access in your device settings. Sanjaal checks again when you return.': 'डिभाइस सेटिङमा पहुँच परिवर्तन गर्नुहोस्। फर्किएपछि सञ्जालले फेरि जाँच्छ।',
  'Opening settings...': 'सेटिङ खुल्दै छ...',
  'Permission settings do not confirm that camera, microphone or playback works.': 'अनुमति भएकोले मात्र क्यामेरा, माइक्रोफोन वा भिडियो चल्ने पुष्टि हुँदैन।',
  'Selected access applies only to the photos and videos you chose.': 'छानिएको पहुँच तपाईंले रोजेका तस्बिर र भिडियोमा मात्र लागू हुन्छ।',
  'Post unavailable': 'पोस्ट उपलब्ध छैन',
  'This post was removed or is no longer available to you.': 'यो पोस्ट हटाइएको छ वा अब तपाईंका लागि उपलब्ध छैन।',
  'Post could not be loaded.': 'पोस्ट लोड गर्न सकिएन।',
  'Glass changed for now, but could not be saved.': 'अहिलेका लागि ग्लास फेरिएको छ, तर सुरक्षित गर्न सकिएन।',
  'Appearance changed for now, but could not be saved. Choose it again to retry.': 'अहिलेका लागि रूप फेरिएको छ, तर सुरक्षित गर्न सकिएन। फेरि प्रयास गर्न उही विकल्प छान्नुहोस्।',
  'Language changed for now, but could not be saved. Choose it again to retry.': 'अहिलेका लागि भाषा फेरिएको छ, तर सुरक्षित गर्न सकिएन। फेरि प्रयास गर्न उही भाषा छान्नुहोस्।',
  'Device preferences could not be loaded.': 'यन्त्रमा सुरक्षित सेटिङहरू खोल्न सकिएन।',
  'Your saved settings were not reset. Try again. If this continues, close and reopen Sanjaal.': 'तपाईंका सुरक्षित सेटिङहरू मेटाइएका छैनन्। फेरि प्रयास गर्नुहोस्। समस्या रहिरहेमा सञ्जाल बन्द गरेर फेरि खोल्नुहोस्।',
  'Transparency': 'पारदर्शिता',
  'Ultra clear': 'धेरै पारदर्शी',
  'Fully tinted': 'गाढा रङ',
  'Reduce glass': 'पारदर्शिता घटाउनुहोस्',
  'Solid surfaces instead of glass': 'पारदर्शीको सट्टा ठोस सतह',
  'This screen is from an earlier sign-in. Go back to continue.': 'यो पर्दा अघिल्लो साइन-इनको हो। जारी राख्न पछाडि फर्कनुहोस्।',
  "You're signed out. Go back to sign in.": 'तपाईं साइन आउट हुनुभएको छ। साइन इन गर्न पछाडि फर्कनुहोस्।',
  'Back to account': 'खातामा फर्कनुहोस्',

  'Checking call status': 'कलको अवस्था जाँचिँदै छ',
  'Call status could not be checked. No action was repeated.': 'कलको अवस्था जाँच्न सकिएन। कुनै काम दोहोर्‍याइएको छैन।',
  'This call was answered.': 'यो कल स्वीकार गरियो।',
  'This call was declined.': 'यो कल अस्वीकार गरियो।',
  'This call was missed.': 'यो कल छुट्यो।',
  'This call has ended.': 'यो कल समाप्त भयो।',
  'Call status is unknown.': 'कलको अवस्था थाहा भएन।',
  'You are not connected on this screen.': 'यो पर्दामा तपाईं कलमा जोडिनुभएको छैन।',
  'Check call status': 'कलको अवस्था जाँच्नुहोस्',
  'Join this call': 'यो कलमा जोडिनुहोस्',

  'Could not load this.': 'यो देखाउन सकिएन।',
  'Could not confirm the result. Check before trying again.': 'नतिजा पुष्टि भएन। फेरि प्रयास गर्नुअघि जाँच्नुहोस्।',

  'Amount must be between 1 and 100000 coins.': 'रकम १ देखि १००००० सिक्कासम्म हुनुपर्छ।',
  'Cash out between 500 and 100000 coins at a time.': 'एक पटकमा ५०० देखि १००००० सिक्कासम्म झिक्न सकिन्छ।',
  'A group can have at most 50 members.': 'समूहमा बढीमा ५० सदस्य हुन सक्छन्।',
  'A poll needs a question and 2 to 4 different options, without media.': 'मतदानमा प्रश्न र २ देखि ४ फरक विकल्प चाहिन्छ। मिडिया राख्न मिल्दैन।',
  'A post needs text or media.': 'पोस्टमा लेखाइ वा मिडिया चाहिन्छ।',
  'A reel needs exactly one video.': 'रिलमा एउटा मात्र भिडियो चाहिन्छ।',
  'Calls are not available yet.': 'कल सुविधा अझै उपलब्ध छैन।',
  'Cash out is not switched on yet.': 'रकम झिक्ने सुविधा अझै खुलेको छैन।',
  'Live rooms are not available yet.': 'लाइभ कोठा अझै उपलब्ध छैनन्।',
  'Not enough coins.': 'पर्याप्त सिक्का छैनन्।',
  'One or more users were not found.': 'एक वा बढी प्रयोगकर्ता भेटिएनन्।',
  'Only groups have a member list.': 'समूहमा मात्र सदस्य सूची हुन्छ।',
  'Only groups have a name.': 'समूहको मात्र नाम राख्न मिल्छ।',
  'Only the group owner can rename it.': 'समूह बनाउनेले मात्र यसको नाम बदल्न सक्छन्।',
  'Only the host of a live room can do that.': 'लाइभ कोठाको सञ्चालकले मात्र यो गर्न सक्छन्।',
  'Safe upload retries are temporarily unavailable. Your draft is kept.': 'सुरक्षित रूपमा फेरि अपलोड गर्ने सुविधा अहिले उपलब्ध छैन। मस्यौदा सुरक्षित छ।',
  'Selected people changed. Find them again.': 'छानिएका व्यक्तिको विवरण बदलियो। फेरि खोज्नुहोस्।',
  'That request id was already used for a different amount.': 'यो अनुरोध पहिल्यै अर्को रकमका लागि प्रयोग भयो।',
  'The group name cannot be empty.': 'समूहको नाम खाली हुन सक्दैन।',
  'The original upload was removed or expired. It will not be shared again.': 'मूल अपलोड हटाइयो वा म्याद सकियो। यसलाई फेरि साझा गरिने छैन।',
  'This cash out is already being processed and cannot be canceled.': 'यो रकम झिक्ने प्रक्रिया सुरु भइसकेकाले रद्द गर्न मिल्दैन।',
  'This draft was already submitted with different content. Check the original before sharing again.': 'यो मस्यौदा पहिल्यै फरक सामग्रीसहित पठाइयो। फेरि साझा गर्नुअघि मूल सामग्री जाँच्नुहोस्।',
  'This room has ended.': 'यो कोठा बन्द भइसक्यो।',
  'Top up is not switched on yet.': 'सिक्का थप्ने सुविधा अझै खुलेको छैन।',
  'Transfers are unavailable until verification is complete.': 'पुष्टि पूरा नभएसम्म सिक्का पठाउन मिल्दैन।',
  'Unknown gift.': 'यो उपहार उपलब्ध छैन।',
  'User not found.': 'प्रयोगकर्ता भेटिएनन्।',
  'You already have a live room. End it first.': 'तपाईंको लाइभ कोठा चलिरहेको छ। पहिले त्यसलाई बन्द गर्नुहोस्।',
  'You can only leave a group.': 'समूहबाट मात्र बाहिरिन मिल्छ।',
  'You cannot message yourself.': 'आफैँलाई सन्देश पठाउन मिल्दैन।',
  'You cannot send coins to yourself.': 'आफैँलाई सिक्का पठाउन मिल्दैन।',
  'This transfer key already belongs to different details.': 'यो स्थानान्तरण पहिल्यै फरक विवरणका लागि प्रयोग भयो।',
  'No member with that username.': 'यो प्रयोगकर्ता नाम भएको सदस्य भेटिएन।',

  'Something went wrong. Check the current state before trying again.': 'समस्या आयो। फेरि प्रयास गर्नुअघि हालको अवस्था जाँच्नुहोस्।',
  'Saved media could not be verified. Nothing was posted.': 'सुरक्षित मिडिया पुष्टि गर्न सकिएन। केही पोस्ट गरिएको छैन।',
  'The request result could not be confirmed. Check its current state before trying again.': 'अनुरोधको नतिजा पुष्टि गर्न सकिएन। फेरि प्रयास गर्नुअघि हालको अवस्था जाँच्नुहोस्।',
  'Check the details and try again.': 'विवरण जाँचेर फेरि प्रयास गर्नुहोस्।',
  'You do not have access to do that.': 'तपाईंलाई यो गर्ने अनुमति छैन।',
  'This item is unavailable.': 'यो सामग्री उपलब्ध छैन।',

  'Account recovery': 'खाता पुनःप्राप्ति',
  'Forgot password?': 'पासवर्ड बिर्सनुभयो?',
  'Check your inbox': 'आफ्नो इमेल जाँच्नुहोस्',
  'If an account uses that email, you will receive a link to reset your password.': 'यो इमेलमा खाता छ भने पासवर्ड बदल्ने लिङ्क प्राप्त गर्नुहुनेछ।',
  'Check your spam folder too. Only the newest reset link can be used.': 'स्प्याम फोल्डर पनि जाँच्नुहोस्। सबैभन्दा नयाँ लिङ्क मात्र प्रयोग गर्न सकिन्छ।',
  'Back to sign in': 'साइन इनमा फर्कनुहोस्',
  'Use a different email': 'अर्को इमेल प्रयोग गर्नुहोस्',
  'Enter the email you use for Sanjaal.': 'सञ्जालमा प्रयोग गर्ने इमेल लेख्नुहोस्।',
  'Send reset link': 'पासवर्ड बदल्ने लिङ्क पठाउनुहोस्',
  'Sending reset link': 'लिङ्क पठाइँदै छ',
  'Used a sign-in provider instead? Reset your password with that provider.': 'अर्को सेवाबाट साइन इन गर्नुभएको हो? त्यही सेवाबाट पासवर्ड बदल्नुहोस्।',
  'Too many attempts. Wait a moment, then try again.': 'धेरै पटक प्रयास भयो। केही समयपछि फेरि प्रयास गर्नुहोस्।',
  'Could not create your account. Try again.': 'खाता बनाउन सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Your account was created. Sign in to continue.': 'खाता बन्यो। अगाडि बढ्न साइन इन गर्नुहोस्।',
  'Your password does not meet the account security rules. Choose a stronger password.': 'यो पासवर्डले खाताको सुरक्षा नियम पूरा गर्दैन। अझ सुरक्षित पासवर्ड छान्नुहोस्।',
  'Could not send the reset link. Try again.': 'पासवर्ड बदल्ने लिङ्क पठाउन सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Wait a minute before requesting another reset link.': 'अर्को लिङ्क माग्नुअघि एक मिनेट पर्खनुहोस्।',

  'Media controls failed. Leave this call. Microphone or camera state could not be confirmed.': 'मिडिया नियन्त्रणमा समस्या आयो। यो कलबाट बाहिर निस्कनुहोस्। माइक्रोफोन वा क्यामेराको अवस्था पुष्टि गर्न सकिएन।',
  'Microphone state could not be confirmed. Leave this room.': 'माइक्रोफोनको अवस्था पुष्टि गर्न सकिएन। यो कोठाबाट बाहिर निस्कनुहोस्।',
  'Could not start the call. Check your connection and microphone permission.': 'कल सुरु गर्न सकिएन। आफ्नो जडान र माइक्रोफोनको अनुमति जाँच्नुहोस्।',
  'Connecting...': 'जोडिँदै छ...',
  'Reconnecting...': 'फेरि जोडिँदै छ...',
  'Connected': 'जोडियो',
  'Disconnected': 'जडान टुट्यो',
  'Could not connect.': 'जोड्न सकिएन।',
  'Call disconnected. End this call and try again.': 'कलको जडान टुट्यो। यो कल समाप्त गरेर फेरि प्रयास गर्नुहोस्।',
  'Waiting for others to join': 'अरू सहभागीहरूलाई पर्खिँदै',
  'Unmute microphone': 'माइक्रोफोन अनम्युट गर्नुहोस्',
  'Mute microphone': 'माइक्रोफोन म्युट गर्नुहोस्',
  'Turn camera off': 'क्यामेरा बन्द गर्नुहोस्',
  'Turn camera on': 'क्यामेरा खोल्नुहोस्',
  'Your camera preview': 'तपाईंको क्यामेराको पूर्वावलोकन',
  'Open saved group draft': 'सुरक्षित समूह मस्यौदा खोल्नुहोस्',
  'Save group draft': 'समूह मस्यौदा सुरक्षित गर्नुहोस्',
  'Delete saved group draft': 'सुरक्षित समूह मस्यौदा हटाउनुहोस्',
  'Delete saved group draft?': 'सुरक्षित समूह मस्यौदा हटाउने?',
  'Group draft saved on this device. No group was created.': 'समूह मस्यौदा यस उपकरणमा सुरक्षित भयो। कुनै समूह बनाइएको छैन।',
  'Save or clear this group before opening the saved copy.': 'सुरक्षित प्रति खोल्नुअघि यो समूह सुरक्षित वा खाली गर्नुहोस्।',
  'No saved group draft.': 'सुरक्षित समूह मस्यौदा छैन।',
  'This group may already exist. Check Chats before starting it again.': 'यो समूह पहिले नै बनेको हुन सक्छ। फेरि सुरु गर्नुअघि च्याट हेर्नुहोस्।',
  'This removes only the local plan, not a group that may already exist. Check Chats before starting it again.': 'यसले यस उपकरणको योजना मात्र हटाउँछ, पहिले नै बनेको समूह होइन। फेरि सुरु गर्नुअघि च्याट हेर्नुहोस्।',
  'Local group plan. People are checked again before creation. Nothing starts automatically.': 'यस उपकरणको समूह योजना। समूह बनाउनुअघि सदस्य फेरि जाँचिन्छन्। केही पनि आफैँ सुरु हुँदैन।',
  'Save group changes before creating it.': 'समूह बनाउनुअघि परिवर्तन सुरक्षित गर्नुहोस्।',
  'A selected person changed or is unavailable. Remove and find them again before creating this group.': 'छानिएको व्यक्तिको विवरण फेरिएको छ वा उपलब्ध छैन। समूह बनाउनुअघि हटाएर फेरि खोज्नुहोस्।',
  'Could not verify the saved group. Nothing was created. Try again.': 'सुरक्षित समूह जाँच्न सकिएन। केही बनाइएको छैन। फेरि प्रयास गर्नुहोस्।',
  'Saved groups need the member-check server update. Your draft is still here.': 'सुरक्षित समूहका लागि सदस्य जाँच्ने सर्भर अद्यावधिक चाहिन्छ। तपाईंको मस्यौदा यहीँ छ।',

  'This chat belongs to another signed-in session. Close it and sign in again to continue.': 'यो च्याट अर्को साइन-इन सत्रको हो। अगाडि बढ्न यसलाई बन्द गरेर फेरि साइन इन गर्नुहोस्।',
  'This private media link is not supported.': 'यो निजी मिडिया लिङ्क चल्दैन।',
  'This photo is unavailable.': 'यो तस्बिर उपलब्ध छैन।',
  'Could not read stories. Try again.': 'स्टोरी पढ्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'No upload details to show.': 'देखाउनका लागि अपलोडको विवरण छैन।',
  'Upload safety info could not be cleared. Uploading is paused.': 'अपलोडको सुरक्षा जानकारी हटाउन सकिएन। अपलोड रोकिएको छ।',
  'Your upload was confirmed, but its safety info could not be cleared. Open the original before starting another.': 'तपाईंको अपलोड पुष्टि भयो, तर यसको सुरक्षा जानकारी हटाउन सकिएन। अर्को सुरु गर्नुअघि मूल पोस्ट वा स्टोरी खोल्नुहोस्।',
  'Upload safety info could not be saved. Nothing was sent.': 'अपलोडको सुरक्षा जानकारी सुरक्षित गर्न सकिएन। केही पनि पठाइएको छैन।',
  'Earlier upload safety info could not be read. Uploading is paused.': 'अघिल्लो अपलोडको सुरक्षा जानकारी पढ्न सकिएन। अपलोड रोकिएको छ।',
  'An earlier upload may already be posted. Check your profile before starting another.': 'अघिल्लो अपलोड पोस्ट भइसकेको हुन सक्छ। अर्को सुरु गर्नुअघि आफ्नो प्रोफाइल जाँच्नुहोस्।',
  'Details': 'विवरण',
  'Upload details': 'अपलोडको विवरण',
  'Camera or media picker could not be opened. Try again.': 'क्यामेरा वा मिडिया छान्ने सुविधा खोल्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Open device settings': 'फोनको सेटिङ खोल्नुहोस्',
  'Device settings could not be opened. Open Settings manually, then return to Sanjaal.': 'फोनको सेटिङ खोल्न सकिएन। आफैँ सेटिङ खोल्नुहोस्, त्यसपछि सञ्जालमा फर्कनुहोस्।',
  'Camera or microphone access is restricted on this device. You may need help from the person who manages it. You can still choose media from your library.': 'यस फोनमा क्यामेरा वा माइक्रोफोनको प्रयोग प्रतिबन्धित छ। फोन व्यवस्थापन गर्ने व्यक्तिको सहयोग चाहिन सक्छ। ग्यालरीबाट मिडिया भने छान्न सक्नुहुन्छ।',
  'Photo permissions could not be opened. Try again.': 'तस्बिरका अनुमति खोल्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  "Sign in again to view this account's local drafts.": 'यो खाताका स्थानीय मस्यौदा हेर्न फेरि साइन इन गर्नुहोस्।',
  'This draft changed. Reopen the saved copy before deleting it.': 'यो मस्यौदा बदलिएको छ। मेटाउनुअघि सुरक्षित मस्यौदा फेरि खोल्नुहोस्।',
  'Sign in to view saved drafts.': 'सुरक्षित मस्यौदा हेर्न साइन इन गर्नुहोस्।',
  'Could not read saved drafts. Nothing was replaced.': 'सुरक्षित मस्यौदा पढ्न सकिएन। केही पनि बदलिएको छैन।',
  'Untitled poll': 'शीर्षक नभएको मतदान',
  "Sign in again to view this account's settings.": 'यो खाताको सेटिङ हेर्न फेरि साइन इन गर्नुहोस्।',
  'Chats could not be loaded.': 'च्याटहरू लोड हुन सकेनन्।',
  'No messages yet': 'अहिलेसम्म सन्देश छैन',
  'Shared a post': 'पोस्ट साझा गर्नुभयो',
  'Unpin': 'पिन हटाउनुहोस्',
  'Pin to top': 'माथि पिन गर्नुहोस्',
  'Unarchive': 'अभिलेखबाट हटाउनुहोस्',
  'Archive': 'अभिलेखमा राख्नुहोस्',
  'Archived': 'अभिलेख',
  'Back to chats': 'च्याटमा फर्कनुहोस्',
  'Archived chats': 'अभिलेखमा राखिएका च्याटहरू',
  'More': 'थप',
  'Calls could not be loaded.': 'कलहरू लोड हुन सकेनन्।',
  'This room may already be live. Check rooms before starting another.': 'यो रुम पहिले नै लाइभ भएको हुन सक्छ। अर्को सुरु गर्नुअघि रुमहरू हेर्नुहोस्।',
  'Check rooms': 'रुमहरू हेर्नुहोस्',
  'Start another room': 'अर्को रुम सुरु गर्नुहोस्',
  'Start another room?': 'अर्को रुम सुरु गर्ने?',
  'The earlier room may still be live. Continuing prepares a new room, not a retry.': 'अघिल्लो रुम अझै लाइभ हुन सक्छ। जारी राख्दा नयाँ रुम तयार हुन्छ, पुरानो फेरि प्रयास हुँदैन।',
  'Rooms could not be loaded.': 'रुमहरू लोड हुन सकेनन्।',
  'Hosted by': 'सञ्चालक:',
  'Missed': 'छुटेको',
  'Incoming': 'आएको',
  'Outgoing': 'गरेको',
  'No answer': 'उठाइएन',
  'Search people and #tags': 'मान्छे र #ट्याग खोज्नुहोस्',
  'Find people to follow': 'फलो गर्न मान्छे खोज्नुहोस्',
  'Type a name, a username or a hashtag.': 'नाम, प्रयोगकर्ता नाम वा ह्यासट्याग लेख्नुहोस्।',
  'Search could not be loaded.': 'खोजका नतिजा लोड हुन सकेनन्।',
  'Clear search': 'खोज हटाउनुहोस्',
  'Notifications could not be loaded.': 'सूचनाहरू लोड हुन सकेनन्।',
  'liked your post': 'ले तपाईंको पोस्ट मन पराउनुभयो',
  'commented:': 'ले टिप्पणी गर्नुभयो:',
  'started following you': 'ले तपाईंलाई फलो गर्न थाल्नुभयो',
  'No photo or text posts yet': 'अहिलेसम्म तस्बिर वा लेख पोस्ट छैन',
  'No connection. Check your internet and try again.': 'इन्टरनेट जडान छैन। जडान जाँच गरेर फेरि प्रयास गर्नुहोस्।',
  'The server took too long. Try again.': 'सर्भरले धेरै समय लियो। फेरि प्रयास गर्नुहोस्।',
  'Please sign in again.': 'कृपया फेरि साइन इन गर्नुहोस्।',
  'You have not blocked anyone': 'तपाईंले कसैलाई ब्लक गर्नुभएको छैन',
  'Blocked people could not be loaded.': 'ब्लक गरिएका व्यक्तिहरू लोड हुन सकेनन्।',
  "Version": "संस्करण",
  "Unavailable": "उपलब्ध छैन",
  "A community app for Nepalis: a feed, short videos, chat, calls and a coin wallet.": "नेपाली समुदायको एप: फिड, छोटा भिडियो, च्याट, कल र सिक्का वालेट।",
  "App updates": "एप अद्यावधिक",
  "Publisher": "प्रकाशक",
  "Privacy": "गोपनीयता",
  "Terms": "सर्तहरू",
  "Open source licences": "खुला स्रोत इजाजतपत्रहरू",
  "View licences": "इजाजतपत्रहरू हेर्नुहोस्",
  "We store your email, username, display name, what you post and your messages so the app can work. We do not run ads, we do not sell your data and we do not track you across other apps. To delete your account and data, write to contact@fintex.au.": "एप सञ्चालन गर्न हामी तपाईंको इमेल, प्रयोगकर्ता नाम, देखाइने नाम, पोस्ट र सन्देशहरू राख्छौँ। हामी विज्ञापन देखाउँदैनौँ, तपाईंको डाटा बेच्दैनौँ र अन्य एपमा तपाईंलाई पछ्याउँदैनौँ। आफ्नो खाता र डाटा मेटाउन contact@fintex.au मा लेख्नुहोस्।",
  "Be kind. Do not post illegal content, spam or other people's private details. We may remove content or accounts that break these rules. Coins are an in-app balance.": "सम्मानपूर्वक व्यवहार गर्नुहोस्। गैरकानुनी सामग्री, स्प्याम वा अरूका निजी विवरण पोस्ट नगर्नुहोस्। यी नियम उल्लङ्घन गर्ने सामग्री वा खाता हामी हटाउन सक्छौँ। सिक्का एपभित्रको मौज्दात हो।",
  "Check Google Play for a newer full app build.": "एपको नयाँ पूर्ण संस्करणका लागि Google Play मा जाँच गर्नुहोस्।",
  "Checking Google Play...": "Google Play मा जाँच हुँदै छ...",
  "Google Play reports no newer build for this account.": "Google Play अनुसार यो खाताका लागि नयाँ संस्करण छैन।",
  "A newer build is available. Download it with Google Play.": "नयाँ संस्करण उपलब्ध छ। Google Play बाट डाउनलोड गर्नुहोस्।",
  "Choose whether to download in the Google Play dialog.": "Google Play को संवादमा डाउनलोड गर्ने वा नगर्ने रोज्नुहोस्।",
  "Downloading with Google Play. You can keep using Sanjaal.": "Google Play बाट डाउनलोड हुँदै छ। सञ्जाल चलाइरहन सक्नुहुन्छ।",
  "Update downloaded. Save your work before restarting.": "अद्यावधिक डाउनलोड भयो। पुनः सुरु गर्नुअघि आफ्नो काम सुरक्षित गर्नुहोस्।",
  "Google Play is installing the update and may restart Sanjaal.": "Google Play ले अद्यावधिक स्थापना गर्दै छ र सञ्जाल पुनः सुरु हुन सक्छ।",
  "Could not offer an update. Check your connection and use the Google Play account that installed Sanjaal.": "अद्यावधिक उपलब्ध गराउन सकिएन। इन्टरनेट जाँच गर्नुहोस् र सञ्जाल स्थापना गरेको Google Play खाता प्रयोग गर्नुहोस्।",
  "Update canceled. Your current app is unchanged.": "अद्यावधिक रद्द भयो। हालको एप परिवर्तन भएको छैन।",
  "The update did not finish. Check Google Play and try again.": "अद्यावधिक पूरा भएन। Google Play जाँच गरी फेरि प्रयास गर्नुहोस्।",
  "Install full app updates through your app store. In-app updates are available only on Android with Google Play.": "पूर्ण एप अद्यावधिक आफ्नो एप स्टोरबाट स्थापना गर्नुहोस्। एपभित्र अद्यावधिक गर्ने सुविधा Google Play भएको Android मा मात्र उपलब्ध छ।",
  "Restart and install": "पुनः सुरु गरी स्थापना गर्नुहोस्",
  "Download update": "अद्यावधिक डाउनलोड गर्नुहोस्",
  "Check for updates": "अद्यावधिक जाँच गर्नुहोस्",
  "These are full app updates, not background code patches.": "यी पूर्ण एप अद्यावधिक हुन्, पृष्ठभूमिमा कोड मात्र फेरिने अद्यावधिक होइनन्।",

  'No messages yet. Say hello to the room.': 'अहिलेसम्म सन्देश छैन। कोठामा नमस्ते भन्नुहोस्।',
  'Unmute': 'अनम्युट',
  'Mute': 'म्युट',
  'You can speak. Tap Unmute when ready.': 'तपाईं बोल्न सक्नुहुन्छ। तयार भएपछि अनम्युट थिच्नुहोस्।',
  'Push notifications': 'पुश सूचनाहरू',
  'Not set up yet': 'अझै सेट अप गरिएको छैन',
  'Checking notification permission...': 'सूचनाको अनुमति जाँच हुँदैछ...',
  'Off: allow notifications in system settings': 'बन्द छ: फोनको सेटिङमा सूचना अनुमति दिनुहोस्',
  'Off: no device token. Try again after reopening Sanjaal': 'फोन दर्ता हुन सकेन। सञ्जाल फेरि खोलेर प्रयास गर्नुहोस्',
  'Device registered. Push delivery has not been verified': 'फोन दर्ता भयो। सूचना आइपुग्ने कुरा अझै जाँचिएको छैन',
  'Notification registration needs another try': 'सूचनाका लागि फेरि दर्ता गर्नुपर्छ',
  'Not available on this device yet. Try again after reopening Sanjaal': 'यो फोनमा अहिले उपलब्ध छैन। सञ्जाल फेरि खोलेर प्रयास गर्नुहोस्',
  'Signing out of notifications...': 'सूचनाबाट साइन आउट हुँदैछ...',
  'Local notification token removed': 'फोनबाट सूचनाको टोकन हटाइयो',
  'Signed out. Notification token cleanup could not be confirmed': 'साइन आउट भयो। सूचनाको टोकन हटेको पुष्टि हुन सकेन',
  'Saved drafts': 'सुरक्षित मस्यौदाहरू',
  'Text drafts could not be read. Nothing was replaced.': 'लेखका मस्यौदा पढ्न सकिएन। केही फेरिएको छैन।',
  'Media drafts could not be read. Nothing was replaced.': 'मिडियाका मस्यौदा पढ्न सकिएन। केही फेरिएको छैन।',
  'Story draft': 'स्टोरीको मस्यौदा',
  'No saved drafts yet. Use the bookmark while writing a post or story.': 'सुरक्षित मस्यौदा छैनन्। पोस्ट वा स्टोरी लेख्दा मस्यौदा सुरक्षित गर्ने बटन प्रयोग गर्नुहोस्।',
  'Save media draft': 'मिडियाको मस्यौदा सुरक्षित गर्नुहोस्',
  'Photo draft': 'तस्बिरको मस्यौदा',
  'Video draft': 'भिडियोको मस्यौदा',
  'Media draft saved on this device. Nothing was posted.': 'मिडियाको मस्यौदा यही फोनमा सुरक्षित भयो। केही पोस्ट भएको छैन।',
  'Text, polls, photos and videos saved only on this device for this account. Media drafts are encrypted. Nothing posts automatically.': 'यस खाताका लेख, मतदान, तस्बिर र भिडियो यही फोनमा मात्र सुरक्षित हुन्छन्। मिडियाका मस्यौदा गुप्तीकरण गरिएका हुन्छन्। केही पनि आफैँ पोस्ट हुँदैन।',
  'This saved draft may already be posted. Check your profile before preparing a separate upload.': 'यो सुरक्षित मस्यौदा पोस्ट भइसकेको हुन सक्छ। छुट्टै अपलोड तयार गर्नुअघि आफ्नो प्रोफाइल जाँच्नुहोस्।',
  'Prepare a separate upload': 'छुट्टै अपलोड तयार गर्नुहोस्',
  'Check earlier upload before posting again': 'फेरि पोस्ट गर्नुअघि अघिल्लो अपलोड जाँच्नुहोस्',
  'Save media changes before posting this draft.': 'यो मस्यौदा पोस्ट गर्नुअघि मिडियाका परिवर्तन सुरक्षित गर्नुहोस्।',

  'Save text draft': 'लेखको मस्यौदा सुरक्षित गर्नुहोस्',
  'Text and polls, saved only on this device for this account. Photos and videos are not saved.': 'यस खाताका लेख र मतदानका मस्यौदा यही फोनमा मात्र सुरक्षित हुन्छन्। तस्बिर र भिडियो सुरक्षित हुँदैनन्।',
  'Drafts never post automatically. Signing out hides them until this account returns. Delete drafts here to remove them from this device.': 'मस्यौदा आफैँ पोस्ट हुँदैनन्। साइन आउट गरेपछि यही खातामा फेरि साइन इन नगरेसम्म देखिँदैनन्। फोनबाट हटाउन मस्यौदा यहाँ मेटाउनुहोस्।',
  'Text draft': 'लेखको मस्यौदा',
  'Poll draft': 'मतदानको मस्यौदा',
  'Delete draft': 'मस्यौदा मेटाउनुहोस्',
  'Delete this local draft?': 'फोनमा सुरक्षित यो मस्यौदा मेटाउने?',
  'This removes only the saved copy on this device, not any published post.': 'यसले फोनमा सुरक्षित प्रति मात्र मेटाउँछ, पोस्ट भइसकेको सामग्री होइन।',
  'No saved drafts yet. Use Save text draft while writing a post.': 'सुरक्षित मस्यौदा छैनन्। पोस्ट लेख्दा मस्यौदा सुरक्षित गर्ने बटन प्रयोग गर्नुहोस्।',
  'Sign in to save drafts on this device.': 'यो फोनमा मस्यौदा सुरक्षित गर्न साइन इन गर्नुहोस्।',
  'Only text and poll options can be saved for now. Photos and videos are not saved.': 'अहिले लेख र मतदानका विकल्प मात्र सुरक्षित गर्न सकिन्छ। तस्बिर र भिडियो सुरक्षित हुँदैनन्।',
  'Draft saved on this device. Find it in Settings > Saved drafts. Nothing was posted.': 'मस्यौदा यही फोनमा सुरक्षित भयो। सेटिङको सुरक्षित मस्यौदामा हेर्नुहोस्। केही पोस्ट भएको छैन।',
  'You are signed out. Close this dialog and sign in to use your wallet.': 'तपाईं साइन आउट हुनुहुन्छ। वालेट प्रयोग गर्न यो संवाद बन्द गरेर साइन इन गर्नुहोस्।',
  'Your sign-in changed. This wallet has been closed.': 'तपाईंको साइन-इन बदलियो। यो वालेट बन्द गरिएको छ।',
  'Open current wallet': 'हालको वालेट खोल्नुहोस्',
  'Your sign-in changed. Close this dialog to open your current wallet.': 'तपाईंको साइन-इन बदलियो। हालको वालेट खोल्न यो संवाद बन्द गर्नुहोस्।',
  'Polls are not available for this session. Keep the draft or remove the poll to post text.': 'यो सत्रमा मतदान उपलब्ध छैन। मस्यौदा राख्नुहोस् वा मतदान हटाएर लेख पोस्ट गर्नुहोस्।',

  'Minimize call': 'कल सानो बनाउनुहोस्',
  'Return to call': 'कलमा फर्कनुहोस्',
  'Microphone on': 'माइक्रोफोन खुला छ',
  'Microphone off': 'माइक्रोफोन बन्द छ',
  'Camera on': 'क्यामेरा खुला छ',
  'Camera off': 'क्यामेरा बन्द छ',
  'Check microphone and camera state in the call.': 'माइक्रोफोन र क्यामेराको अवस्था कलमा हेर्नुहोस्।',
  'Ending the previous call. Please wait.': 'अघिल्लो कल बन्द हुँदै छ। कृपया पर्खनुहोस्।',
  'End the current call before starting another.': 'अर्को कल गर्नुअघि अहिलेको कल समाप्त गर्नुहोस्।',
  'Call cleanup could not be confirmed. Force close Sanjaal, then reopen it before starting another call.': 'कलको क्यामेरा वा माइक्रोफोन बन्द भएको पुष्टि हुन सकेन। अर्को कल गर्नुअघि सञ्जाल एप पूरै बन्द गरेर फेरि खोल्नुहोस्।',
  'Pause recording': 'रेकर्डिङ केही बेर रोक्नुहोस्',
  'Resume recording': 'रेकर्डिङ फेरि सुरु गर्नुहोस्',
  'Pausing recording...': 'रेकर्डिङ केही बेर रोकिँदै...',
  'Resuming recording...': 'रेकर्डिङ फेरि सुरु हुँदै...',
  'Paused': 'अस्थायी रोकिएको',
  'Recording controls failed. Your saved clip is ready to review. Nothing was posted.': 'रेकर्डिङ नियन्त्रण असफल भयो। सुरक्षित क्लिप हेर्न तयार छ। केही पोस्ट भएको छैन।',
  'Recording controls failed and no clip could be recovered. Nothing was posted.': 'रेकर्डिङ नियन्त्रण असफल भयो र क्लिप पुनः प्राप्त हुन सकेन। केही पोस्ट भएको छैन।',
  'Camera cleanup could not be confirmed. Force close Sanjaal, then reopen it before using the camera again. Nothing was posted.': 'क्यामेरा बन्द भएको पुष्टि हुन सकेन। फेरि क्यामेरा प्रयोग गर्नुअघि सञ्जाल एप पूरै बन्द गरेर खोल्नुहोस्। केही पोस्ट भएको छैन।',
  'Capture timer': 'खिच्ने टाइमर',
  'Cancel countdown': 'काउन्टडाउन रद्द गर्नुहोस्',
  'Photo in': 'तस्बिर खिच्न बाँकी',
  'Recording starts in': 'रेकर्डिङ सुरु हुन बाँकी',
  'Off': 'बन्द',
  'Take a photo': 'तस्बिर खिच्नुहोस्',
  'Stop recording': 'रेकर्डिङ रोक्नुहोस्',
  'Start recording': 'रेकर्डिङ सुरु गर्नुहोस्',
  'Flash off': 'फ्ल्यास बन्द',
  'Flash on': 'फ्ल्यास खुला',
  'Add to story': 'स्टोरीमा थप्नुहोस्',
  'Video': 'भिडियो',
  'seconds': 'सेकेन्ड',
  'Your media could not be loaded.': 'तस्बिर वा भिडियो लोड हुन सकेन।',
  'Your interrupted capture is ready to review. Nothing has been posted.': 'रोकिएको रेकर्डिङ हेर्न तयार छ। केही पनि पोस्ट भएको छैन।',
  'Videos': 'भिडियोहरू',
  'The interrupted recording could not be recovered. Nothing was posted.': 'रोकिएको रेकर्डिङ फिर्ता पाउन सकिएन। केही पोस्ट भएको छैन।',
  'The camera is unavailable. Try again or choose media from your library.': 'क्यामेरा उपलब्ध छैन। फेरि प्रयास गर्नुहोस् वा ग्यालरीबाट छान्नुहोस्।',
  'That item is unavailable. Check your connection or choose another.': 'यो फाइल उपलब्ध छैन। इन्टरनेट जाँच्नुहोस् वा अर्को छान्नुहोस्।',
  'That camera setting is not supported on this device.': 'यो फोनमा क्यामेराको त्यो सेटिङ चल्दैन।',
  'Switch camera': 'क्यामेरा बदल्नुहोस्',
  'Review capture': 'रेकर्डिङ हेर्नुहोस्',
  'Recents': 'हालका',
  'Photo permissions': 'तस्बिरको अनुमति',
  'Only the photos and videos you allow are shown.': 'तपाईंले अनुमति दिएका तस्बिर र भिडियो मात्र देखिन्छन्।',
  'Nothing has been posted. Discarding removes this local capture.': 'केही पनि पोस्ट भएको छैन। हटाउँदा यो स्थानीय रेकर्डिङ हट्छ।',
  'No media to show. Choose another album or allow more photos.': 'कुनै तस्बिर वा भिडियो छैन। अर्को एल्बम छान्नुहोस् वा थप तस्बिरलाई अनुमति दिनुहोस्।',
  'Original reference': 'मूल सन्दर्भ',
  'Time unavailable': 'समय उपलब्ध छैन',
  'Your reports': 'तपाईंका रिपोर्टहरू',
  'Report details': 'रिपोर्टको विवरण',
  'Received': 'प्राप्त भयो',
  'In review': 'समीक्षामा छ',
  'Review closed': 'समीक्षा बन्द भयो',
  'Reports could not be loaded. Try again.': 'रिपोर्टहरू लोड गर्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Report details could not be loaded. Try again.': 'रिपोर्टको विवरण लोड गर्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Only reports submitted by this account appear here. Review status does not confirm content removal.': 'यो खाताबाट पठाइएका रिपोर्टहरू मात्र यहाँ देखिन्छन्। समीक्षाको स्थितिले सामग्री हटाइएको पुष्टि गर्दैन।',
  'Report history is not available on this server yet.': 'यो सर्भरमा रिपोर्टको इतिहास अझै उपलब्ध छैन।',
  'No reports yet. Reports you submit from a post or profile will appear here.': 'अहिलेसम्म रिपोर्ट छैन। पोस्ट वा प्रोफाइलबाट पठाइएका रिपोर्टहरू यहाँ देखिनेछन्।',
  'Review status does not confirm that content was removed.': 'समीक्षाको स्थितिले सामग्री हटाइएको पुष्टि गर्दैन।',
  'Receipt': 'प्राप्तिको प्रमाण',
  'Original report': 'मूल रिपोर्ट',
  'Status history': 'स्थितिको इतिहास',
  'Times are shown in your device time zone.': 'समय तपाईंको उपकरणको समय क्षेत्रमा देखाइएको छ।',
  'Report received': 'रिपोर्ट प्राप्त भयो',
  'Your report has a receipt. You can check its review status in Your reports.': 'तपाईंको रिपोर्टको प्रमाण उपलब्ध छ। तपाईंका रिपोर्टहरूमा समीक्षाको स्थिति हेर्न सक्नुहुन्छ।',
  'View report': 'रिपोर्ट हेर्नुहोस्',
  'Report submitted.': 'रिपोर्ट पठाइयो।',
  'Report result unconfirmed. Check Your reports before submitting again.': 'रिपोर्टको नतिजा पुष्टि भएन। फेरि पठाउनुअघि तपाईंका रिपोर्टहरू हेर्नुहोस्।',
  'Abuse or harassment': 'दुर्व्यवहार वा उत्पीडन',
  'Scam or fraud': 'ठगी वा जालसाजी',
  'Something else': 'अन्य कारण',
  'Spam': 'स्प्याम',
  'Nudity': 'नग्नता',
  'Violence': 'हिंसा',
  'Comment': 'टिप्पणी',
  'Done': 'सकियो',
  'Load more': 'थप लोड गर्नुहोस्',
  'Discard this recording?': 'यो रेकर्डिङ हटाउने?',
  'Device picker': 'फोनबाट छान्नुहोस्',
  'Close camera': 'क्यामेरा बन्द गर्नुहोस्',
  'Latest messages': 'नयाँ सन्देशतिर',
  'Pause story': 'स्टोरी रोक्नुहोस्',
  'Resume story': 'स्टोरी फेरि चलाउनुहोस्',
  'Voice message position': 'आवाज सन्देशको स्थान',
  'Could not move within this voice message.': 'यो आवाज सन्देशको स्थान बदल्न सकिएन।',
  'Read full caption': 'पूरा पढ्नुहोस्',
  'Close': 'बन्द गर्नुहोस्',
  'Close without confirming delivery?': 'डेलिभरी पुष्टि नगरी बन्द गर्ने?',
  'Check the original chat before sharing this post again. This screen will not keep the retry.': 'यो पोस्ट फेरि साझा गर्नुअघि पहिले छानेको च्याट जाँच्नुहोस्। यो स्क्रिनले पुनः प्रयासको विवरण राख्ने छैन।',
  'Keep checking': 'जाँच गरिरहनुहोस्',
  'Sharing is still in progress.': 'साझा गर्ने काम भइरहेको छ।',
  'Reply to story': 'स्टोरीको जवाफ दिनुहोस्',
  'Story reply': 'स्टोरीको जवाफ',
  'Send reply': 'जवाफ पठाउनुहोस्',
  'Your message': 'तपाईंको सन्देश',
  'Reply sent. Find it in your chat.': 'जवाफ पठाइयो। आफ्नो च्याटमा हेर्नुहोस्।',
  'Only your message goes to this person. The story photo, video and caption are not copied.': 'यस व्यक्तिलाई तपाईंको सन्देश मात्र जान्छ। स्टोरीको फोटो, भिडियो र क्याप्सन प्रतिलिपि हुँदैन।',
  'Story replies are not available on this server.': 'यस सर्भरमा स्टोरीको जवाफ उपलब्ध छैन।',
  'Delivery is unconfirmed. Retry checks the same message, not a second copy. The story or its audience may no longer be available.': 'सन्देश पुगेको पुष्टि छैन। फेरि प्रयास गर्दा उही सन्देश जाँचिन्छ, अर्को प्रतिलिपि होइन। स्टोरी वा त्यसको दर्शक अनुमति अब उपलब्ध नहुन सक्छ।',
  'Leave an unconfirmed reply?': 'पुष्टि नभएको जवाफ छोड्नुहुन्छ?',
  'This message may already be in the chat. Leaving removes this retry copy. Check the chat before sending it again.': 'यो सन्देश च्याटमा पुगिसकेको हुन सक्छ। बाहिर जाँदा यो पुनः प्रयास प्रतिलिपि हट्छ। फेरि पठाउनुअघि च्याट जाँच्नुहोस्।',
  'Story viewers': 'स्टोरी हेर्नेहरू',
  'Delete story': 'स्टोरी मेटाउनुहोस्',
  'Choose photos with the device picker, or allow library access to see your Recents here.': 'फोनको फोटो छनोटबाट छान्नुहोस् वा यहाँ हालका तस्बिर हेर्न ग्यालरीको अनुमति दिनुहोस्।',
  'Choose more photos in your device settings.': 'फोनको सेटिङमा थप तस्बिरलाई अनुमति दिनुहोस्।',
  'Choose more': 'थप छान्नुहोस्',
  'Choose a video up to': 'यति सेकेन्डसम्मको भिडियो छान्नुहोस्:',
  'Choose a video': 'भिडियो छान्नुहोस्',
  'Choose a photo': 'तस्बिर छान्नुहोस्',
  'Camera or microphone access is unavailable. Allow it in your device settings, or choose media from your library.': 'क्यामेरा वा माइक्रोफोनको अनुमति छैन। फोनको सेटिङमा अनुमति दिनुहोस् वा ग्यालरीबाट छान्नुहोस्।',
  'Camera': 'क्यामेरा',
  'All media': 'सबै फोटो र भिडियो',
  'When off, other members cannot send new copies of your posts through Share to chat. You can still share your own posts. Public links and earlier messages are not removed.': 'बन्द हुँदा अरू सदस्यले तपाईंका पोस्ट कुराकानीमा नयाँ रूपमा पठाउन सक्दैनन्। तपाईंले आफ्ना पोस्ट साझेदारी गर्न सक्नुहुन्छ। सार्वजनिक लिङ्क र पुराना सन्देश हट्दैनन्।',
  'This limits new comments and replies. Existing comments stay visible. You can still comment on your own posts.': 'यसले नयाँ टिप्पणी र जवाफ सीमित गर्छ। पुराना टिप्पणी देखिइरहन्छन्। आफ्ना पोस्टमा तपाईंले टिप्पणी गर्न सक्नुहुन्छ।',
  'Comments are limited by this member.': 'यस सदस्यले टिप्पणी सीमित गरेका छन्।',
  'Settings result is unconfirmed. Reload to check before changing them again.': 'सेटिङ सुरक्षित भएको पुष्टि भएन। फेरि परिवर्तन गर्नुअघि पुनः लोड गरेर जाँच्नुहोस्।',
  'Reload current settings': 'हालको सेटिङ फेरि लोड गर्नुहोस्',
  'Settings could not be loaded.': 'सेटिङ लोड हुन सकेन।',
  'This story is unavailable. It may have expired or its audience changed.': 'यो स्टोरी उपलब्ध छैन। यसको समय सकिएको वा हेर्न पाउनेहरूको सेटिङ बदलिएको हुन सक्छ।',
  'Story audience': 'स्टोरी हेर्न पाउनेहरू',
  'Choose close friends or hide your protected stories from someone. This applies to active protected stories and future protected stories.': 'नजिकका साथीहरू छान्नुहोस् वा कसैबाट आफ्ना सुरक्षित स्टोरीहरू लुकाउनुहोस्। यो अहिलेका र आगामी सुरक्षित स्टोरीहरूमा लागू हुन्छ।',
  'Earlier public stories and copies people saved cannot be made private. These settings do not change posts, reels or chats.': 'पहिलेका सार्वजनिक स्टोरी र अरूले सुरक्षित गरेका प्रतिहरू निजी बनाउन सकिँदैन। यी सेटिङले पोस्ट, रिल वा च्याट बदल्दैनन्।',
  'Exact username': 'ठ्याक्कै प्रयोगकर्ता नाम',
  'Find person': 'व्यक्ति खोज्नुहोस्',
  'No story audience changes yet.': 'स्टोरी हेर्न पाउनेहरूको सेटिङ अझै बदलिएको छैन।',
  'Hidden from stories': 'स्टोरीबाट लुकाइएको',
  'Close friend': 'नजिकका साथी',
  'Close friends': 'नजिकका साथीहरू',
  'No extra restrictions': 'थप प्रतिबन्ध छैन',
  'Story audience could not be loaded.': 'स्टोरी हेर्न पाउनेहरूको सेटिङ खोल्न सकिएन।',
  'Story audience saved.': 'स्टोरी हेर्न पाउनेहरूको सेटिङ सुरक्षित भयो।',
  'Can see stories shared with Close friends, even without following you.': 'तपाईंलाई फलो नगरे पनि नजिकका साथीहरूसँग साझा गरिएका स्टोरी हेर्न सक्छन्।',
  'Hide my stories': 'मेरा स्टोरी लुकाउनुहोस्',
  'Cannot view your protected stories, including Close friends stories.': 'नजिकका साथीहरूका लागि राखिएका लगायत तपाईंका सुरक्षित स्टोरीहरू हेर्न सक्दैनन्।',
  'Blocking still takes priority. Earlier public links and saved copies are not removed.': 'ब्लक गरिएका व्यक्तिले हेर्न पाउँदैनन्। पहिलेका सार्वजनिक लिङ्क र सुरक्षित गरिएका प्रतिहरू हट्दैनन्।',
  'Save result is unconfirmed. Reload before making another change.': 'सेभ भएको पुष्टि भएन। फेरि बदल्नुअघि पुनः खोल्नुहोस्।',
  'Story sharing needs the protected-story server update. Your draft is still here.': 'स्टोरी साझा गर्न सर्भरमा सुरक्षित स्टोरीको अपडेट चाहिन्छ। तपाईंको मस्यौदा यहीँ छ।',
  'Who can see this story': 'यो स्टोरी कसले हेर्न सक्छ',
  'Only me': 'म मात्र',
  'Hidden people and blocked people cannot view it. People can save what they see.': 'लुकाइएका वा ब्लक गरिएका व्यक्तिले हेर्न सक्दैनन्। हेर्न पाउनेले त्यसको प्रति राख्न सक्छन्।',
  'Close friends can view it even if they do not follow you. Hide my stories and blocking take priority.': 'नजिकका साथीहरूले फलो नगरे पनि हेर्न सक्छन्। स्टोरी लुकाउने र ब्लक गर्ने सेटिङ पहिले लागू हुन्छन्।',
  'Settings saved.': 'सेटिङ सुरक्षित भयो।',
  'Allow sharing to Sanjaal chats': 'Sanjaal कुराकानीमा साझेदारी गर्न दिनुहोस्',
  'Nobody else': 'अरू कसैले सक्दैन',
  'People you follow': 'तपाईंले फलो गरेका व्यक्तिहरू',
  'Everyone': 'सबैजना',
  'Who can comment on your posts and reels': 'तपाईंका पोस्ट र रिलमा कसले टिप्पणी गर्न सक्छ',
  'Comments and sharing': 'टिप्पणी र साझेदारी',
  'Email contact@fintex.au for help.': 'सहायताका लागि contact@fintex.au मा इमेल गर्नुहोस्।',
  'Email contact@fintex.au to request account deletion.': 'खाता मेटाउन अनुरोध गर्न contact@fintex.au मा इमेल गर्नुहोस्।',
  'Opens a draft in your email app': 'तपाईंको इमेल एपमा मस्यौदा खोल्छ',
  'Delete my account': 'मेरो खाता मेटाउनुहोस्',
  'This removes the local retry copy. It does not remove anything already posted. Check your profile before starting a new upload.': 'यसले फेरि प्रयास गर्न राखिएको स्थानीय प्रति हटाउँछ। पहिले नै पोस्ट भएको कुरा हटाउँदैन। नयाँ अपलोड सुरु गर्नुअघि आफ्नो प्रोफाइल जाँच्नुहोस्।',
  'Check the current upload before starting another.': 'अर्को अपलोड सुरु गर्नुअघि हालको अपलोड जाँच्नुहोस्।',
  'Your story is up.': 'तपाईंको स्टोरी राखियो।',
  'Uploading... Keep the app open.': 'अपलोड हुँदैछ। एप खुला राख्नुहोस्।',
  'Finishing upload...': 'अपलोड पूरा हुँदैछ...',
  'Preparing upload...': 'अपलोड तयार हुँदैछ...',
  'Appearance': 'स्वरूप',
  'Login': 'लगइन',
  'More info and support': 'थप जानकारी र सहायता',
  'Your balance and activity': 'तपाईंको मौज्दात र गतिविधि',
  'Your app and media': 'तपाईंको एप र मिडिया',
  'Who can interact with you': 'तपाईंसँग अन्तरक्रिया गर्न सक्नेहरू',
  'How you use Sanjaal': 'तपाईंले Sanjaal प्रयोग गर्ने तरिका',
  'Your account': 'तपाईंको खाता',
  'No matching settings': 'मिल्ने सेटिङ भेटिएन',
  'Search settings': 'सेटिङ खोज्नुहोस्',
  'Settings and activity': 'सेटिङ र गतिविधि',
  'Review transfer': 'स्थानान्तरण जाँच्नुहोस्',
  'Confirm send': 'पठाउने पुष्टि गर्नुहोस्',
  'Resolve the saved original transfer first.': 'पहिले सुरक्षित गरिएको स्थानान्तरण पुष्टि गर्नुहोस्।',
  'Retry original transfer': 'पहिलेको स्थानान्तरण फेरि प्रयास गर्नुहोस्',
  'Retrying checks the same transfer. It will not send it twice.': 'फेरि प्रयास गर्दा यही स्थानान्तरण जाँचिन्छ। दुई पटक पठाइँदैन।',
  '{amount} coins to @{member}': '@{member} लाई {amount} सिक्का',
  'Original transfer needs confirmation.': 'पहिलेको स्थानान्तरण पुष्टि गर्न बाँकी छ।',
  'Reload pending transfer': 'बाँकी स्थानान्तरण फेरि लोड गर्नुहोस्',
  'Transfers are unavailable until live verification is complete.': 'सुरक्षित स्थानान्तरण तयार नहुँदासम्म सिक्का पठाउन मिल्दैन।',
  'Transfer confirmed.': 'सिक्का पठाएको पुष्टि भयो।',
  'Transfer was not sent because its details could not be saved.': 'विवरण सुरक्षित नभएकाले सिक्का पठाइएको छैन।',
  'Transfer result unconfirmed. Retry only this original transfer.': 'सिक्का पठाएको पुष्टि भएन। यही पहिलेको स्थानान्तरण मात्र फेरि प्रयास गर्नुहोस्।',
  'Pending transfer could not be saved. Sending is paused.': 'बाँकी स्थानान्तरण सुरक्षित भएन। सिक्का पठाउन रोकिएको छ।',
  'Pending transfer could not be read. Sending is paused.': 'बाँकी स्थानान्तरण पढ्न सकिएन। सिक्का पठाउन रोकिएको छ।',
  'The coins leave your balance now. If the payout fails, they come back.': 'अहिले सिक्का तपाईंको मौज्दातबाट घट्छ। भुक्तानी असफल भएमा सिक्का फिर्ता आउँछ।',
  'Cash out requested.': 'रकम निकाल्ने अनुरोध गरियो।',
  'Cash out canceled.': 'रकम निकाल्ने अनुरोध रद्द भयो।',
  'Cash outs': 'रकम निकालेको विवरण',
  'Cash out': 'रकम निकाल्नुहोस्',
  'Wallet action in progress.': 'वालेटको काम भइरहेको छ।',
  'Wallet could not be loaded.': 'वालेट लोड हुन सकेन।',
  'Showing the last loaded balance. Refresh before making changes.': 'पछिल्लो पटक लोड भएको मौज्दात देखाइएको छ। परिवर्तन गर्नुअघि पुनः लोड गर्नुहोस्।',
  'Adding coins is not switched on yet. Cash out is not available.': 'अहिले सिक्का थप्न र रकम निकाल्न मिल्दैन।',
  'Adding coins is not switched on yet.': 'अहिले सिक्का थप्न मिल्दैन।',
  'Cash out is not available yet.': 'अहिले रकम निकाल्न मिल्दैन।',
  'Transfer result unconfirmed. Check Activity before sending again.': 'सिक्का पठाएको पुष्टि भएन। फेरि पठाउनुअघि गतिविधि हेर्नुहोस्।',
  'Cash-out history could not be loaded.': 'रकम निकालेको विवरण लोड हुन सकेन।',
  'Retry cash-out history': 'रकम निकालेको विवरण फेरि लोड गर्नुहोस्',
  'No activity yet.': 'अहिलेसम्म कुनै गतिविधि छैन।',
  'Your coin history appears here.': 'तपाईंको सिक्काको विवरण यहाँ देखिन्छ।',
  'Enter a whole coin amount within your balance.': 'आफ्नो मौज्दातभित्रको पूर्ण सङ्ख्यामा सिक्का लेख्नुहोस्।',
  'Amount in NPR': 'नेपाली रुपैयाँमा रकम',
  '1 rupee = 1 coin. Minimum 10.': '१ रुपैयाँ = १ सिक्का। कम्तीमा १०।',
  'Test mode: no real money moves.': 'परीक्षण मोड: वास्तविक रकम सर्दैन।',
  'Pay with eSewa': 'eSewa बाट तिर्नुहोस्',
  'Note (optional)': 'नोट (वैकल्पिक)',
  'Sent.': 'पठाइयो।',
  'Coins (at least {min})': 'सिक्का (कम्तीमा {min})',
  'Could not open the browser.': 'ब्राउजर खोल्न सकिएन।',
  'Added {amount} coins.': '{amount} सिक्का थपियो।',
  'The payment did not go through. No coins were added.': 'भुक्तानी भएन। कुनै सिक्का थपिएन।',
  'eSewa top up': 'eSewa बाट सिक्का थपियो',
  'From {member}': '{member} बाट',
  'To {member}': '{member} लाई',
  'Gift from {member}': '{member} बाट उपहार',
  'Gift to {member}': '{member} लाई उपहार',
  'Cash out returned': 'निकाल्न राखिएको सिक्का फिर्ता भयो',
  'Requested': 'अनुरोध गरिएको',
  'Processing': 'प्रक्रियामा',
  'Under review': 'समीक्षामा',
  'Paid': 'भुक्तानी भएको',
  'Failed, coins returned': 'असफल, सिक्का फिर्ता भयो',
  'Canceled, coins returned': 'रद्द, सिक्का फिर्ता भयो',
  'Coins': 'सिक्का',
  'Activity': 'गतिविधि',

  'Earlier messages could not be loaded.': 'अघिल्ला सन्देशहरू लोड हुन सकेनन्।',
  'Load earlier messages': 'अघिल्ला सन्देशहरू हेर्नुहोस्',
  'Start of conversation': 'कुराकानीको सुरुवात',
  'New messages': 'नयाँ सन्देशहरू',
  'Messages could not be loaded.': 'सन्देशहरू लोड हुन सकेनन्।',
  'Delivery could not be confirmed.': 'सन्देश पुगेको पुष्टि हुन सकेन।',
  'Delivery unconfirmed. Check before trying again.': 'सन्देश पुगेको पुष्टि भएन। फेरि प्रयास गर्नुअघि जाँच्नुहोस्।',
  'Delivery unconfirmed. Tap to retry.': 'सन्देश पुगेको पुष्टि भएन। फेरि प्रयास गर्न थिच्नुहोस्।',
  'Original message unavailable.': 'पहिलेको सन्देश उपलब्ध छैन।',
  'Your profile is still updating.': 'तपाईंको प्रोफाइल अद्यावधिक हुँदैछ।',
  'Photo saved. Text changes still need Save.': 'फोटो सुरक्षित भयो। लेखेका परिवर्तन सुरक्षित गर्न सेभ थिच्नुहोस्।',
  'Refresh profile': 'प्रोफाइल पुनः लोड गर्नुहोस्',
  'Profile could not be loaded.': 'प्रोफाइल लोड हुन सकेन।',
  'Could not verify this chat. Refresh the profile and try again.': 'यो च्याट पुष्टि गर्न सकिएन। प्रोफाइल ताजा गरी फेरि प्रयास गर्नुहोस्।',
  'That member does not exist.': 'त्यो सदस्य भेटिएन।',
  'Name': 'नाम',
  'Username': 'प्रयोगकर्ता नाम',
  'Bio': 'परिचय',
  'Email': 'इमेल',
  'Email or username': 'इमेल वा प्रयोगकर्ता नाम',
  'Enter a valid email': 'सही इमेल राख्नुहोस्',
  '3 to 30 letters, numbers, dots or underscores': '३ देखि ३० अक्षर, अंक, थोप्ला वा अन्डरस्कोर',
  'Password': 'पासवर्ड',
  'At least 8 characters': 'कम्तीमा ८ अक्षर',
  'Show password': 'पासवर्ड देखाउनुहोस्',
  'Hide password': 'पासवर्ड लुकाउनुहोस्',
  'Continue with Google': 'Google बाट जारी राख्नुहोस्',
  'In testing': 'परीक्षणमा',
  'Social sign in is in testing.': 'सामाजिक खाताबाट साइन इन परीक्षणमा छ।',
  'The first request can take up to a minute while the server wakes up.': 'सर्भर सुरु हुँदा पहिलो अनुरोधमा एक मिनेटसम्म लाग्न सक्छ।',
  'Sign in failed. Try again.': 'साइन इन हुन सकेन। फेरि प्रयास गर्नुहोस्।',
  'Required': 'आवश्यक छ',
  'Change photo': 'फोटो बदल्नुहोस्',
  'Use 3 to 30 letters, numbers, dots or underscores': '३ देखि ३० अक्षर, अंक, डट वा अन्डरस्कोर प्रयोग गर्नुहोस्',

  'Comment posted.': 'टिप्पणी पोस्ट भयो।',
  'Original comment removed. Choose another reply or cancel.': 'पहिलेको टिप्पणी हटाइएको छ। अर्को टिप्पणी छान्नुहोस् वा जवाफ रद्द गर्नुहोस्।',
  'Your comment is still updating.': 'तपाईंको टिप्पणी अद्यावधिक हुँदैछ।',
  'Comments could not be loaded.': 'टिप्पणीहरू लोड हुन सकेनन्।',
  'This comment may already be posted.': 'यो टिप्पणी पोस्ट भइसकेको हुन सक्छ।',
  'Check comments': 'टिप्पणी जाँच्नुहोस्',
  'Write another comment?': 'अर्को टिप्पणी लेख्ने?',
  'New comment': 'नयाँ टिप्पणी',
  'No comments yet': 'अहिलेसम्म टिप्पणी छैन',
  'Say something kind.': 'केही राम्रो कुरा भन्नुहोस्।',
  'Load more comments': 'थप टिप्पणीहरू हेर्नुहोस्',
  'Refresh comments': 'टिप्पणीहरू पुनः लोड गर्नुहोस्',
  'Close comments': 'टिप्पणी बन्द गर्नुहोस्',
  'Replying to': 'जवाफ दिँदै',
  'Block @{u}?': '@{u} लाई ब्लक गर्ने?',
  'Not enough coins. You need {n} more. Add coins from your wallet.': 'पर्याप्त कोइन छैन। तपाईंलाई {n} थप चाहिन्छ। वालेटबाट कोइन थप्नुहोस्।',
  'Sent {g} to @{u}': '@{u} लाई {g} पठाइयो',
  'Send a gift to @{u}': '@{u} लाई उपहार पठाउनुहोस्',
  'Raised hands ({n})': 'हात उठाएका ({n})',
  'Cancel reply': 'जवाफ रद्द गर्नुहोस्',
  'Add a comment': 'टिप्पणी लेख्नुहोस्',
  'Send comment': 'टिप्पणी पठाउनुहोस्',
  'The comment result is unknown.': 'टिप्पणीको नतिजा थाहा भएन।',

  'Open original': 'पहिलेको खोल्नुहोस्',
  'Prepare a new post': 'नयाँ पोस्ट तयार गर्नुहोस्',
  'Prepare a new story': 'नयाँ स्टोरी तयार गर्नुहोस्',
  'Start a separate upload?': 'छुट्टै अपलोड सुरु गर्ने?',
  'Prepare new upload': 'नयाँ अपलोड तयार गर्नुहोस्',
  'The earlier attempt may already be posted. Check it first to avoid a duplicate. Your current draft will be kept.': 'पहिलेको प्रयास पोस्ट भइसकेको हुन सक्छ। दोहोरिन नदिन पहिले जाँच्नुहोस्। तपाईंको हालको मस्यौदा सुरक्षित रहनेछ।',
  'This draft was already shared with different content.': 'यो मस्यौदा फरक सामग्रीसहित पहिले नै साझा भएको छ।',
  'The original upload was removed or expired.': 'पहिलेको अपलोड हटाइएको छ वा म्याद सकिएको छ।',
  'Upload interrupted. Your draft is kept. Retry to check the original result.': 'अपलोड रोकियो। मस्यौदा सुरक्षित छ। पहिलेको नतिजा जाँच्न फेरि प्रयास गर्नुहोस्।',
  'The upload result is unknown. Check your posts or stories before sharing again.': 'अपलोडको नतिजा थाहा भएन। फेरि साझा गर्नुअघि आफ्ना पोस्ट वा स्टोरी जाँच्नुहोस्।',
  'The original story was removed or expired.': 'पहिलेको स्टोरी हटाइएको छ वा म्याद सकिएको छ।',
  'Disappears after 24 hours': '२४ घण्टापछि हराउँछ',
  'Show balance': 'मौज्दात देखाउनुहोस्',
  'Hide balance': 'मौज्दात लुकाउनुहोस्',
  'Gone after 24 hours': '२४ घण्टापछि हराउँछ',
  'Photos or video for your feed': 'तपाईंको फिडका लागि तस्बिर वा भिडियो',
  'Vertical video, up to 90 seconds': 'ठाडो भिडियो, ९० सेकेन्डसम्म',
  'Preview': 'पूर्वावलोकन',
  'Your story': 'तपाईंको स्टोरी',
  'Caption (optional)': 'क्याप्सन (ऐच्छिक)',
  'Share story': 'स्टोरी साझा गर्नुहोस्',
  'Sharing...': 'साझा गर्दै...',
  'Discard this draft?': 'यो मस्यौदा हटाउने?',
  'Leaving will remove this draft from this screen.': 'यहाँबाट निस्कँदा यो मस्यौदा यस स्क्रिनबाट हट्नेछ।',
  'Keep editing': 'सम्पादन जारी राख्नुहोस्',
  'Discard': 'हटाउनुहोस्',
  'Your upload is still in progress.': 'तपाईंको अपलोड जारी छ।',
  'Photo preview unavailable': 'तस्बिरको पूर्वावलोकन उपलब्ध छैन',
  'Retry preview': 'पूर्वावलोकन फेरि प्रयास गर्नुहोस्',
  'File could not be read': 'फाइल पढ्न सकिएन',
  'Video preview unavailable. Your video is still selected.': 'भिडियोको पूर्वावलोकन उपलब्ध छैन। तपाईंको भिडियो चयन भएकै छ।',
  'That file is over 25 MB. Choose a smaller one.': 'यो फाइल २५ एमबीभन्दा ठूलो छ। सानो फाइल छान्नुहोस्।',
  'Updating chat settings': 'च्याट सेटिङ अद्यावधिक हुँदैछ',
  'Could not load more.': 'थप सामग्री लोड हुन सकेन।',
  'Could not refresh.': 'रिफ्रेस हुन सकेन।',
  'Nothing yet': 'अहिलेसम्म केही छैन',
  'Likes, comments and new followers show up here.': 'लाइक, टिप्पणी र नयाँ फलोअरहरू यहाँ देखिन्छन्।',
  'Attach photo': 'तस्बिर संलग्न गर्नुहोस्',
  'Starting': 'सुरु हुँदैछ',
  'Recording': 'रेकर्ड हुँदैछ',
  'Finishing': 'सकिँदैछ',
  'Send voice message': 'आवाज सन्देश पठाउनुहोस्',
  'Microphone permission is needed to record. Allow it in Settings.': 'रेकर्ड गर्न माइक्रोफोनको अनुमति चाहिन्छ। सेटिङमा अनुमति दिनुहोस्।',
  'Could not start recording.': 'रेकर्ड सुरु गर्न सकिएन।',
  'Could not save the recording.': 'रेकर्ड सुरक्षित गर्न सकिएन।',
  'Hold on a little longer. That was too short.': 'अलि लामो रेकर्ड गर्नुहोस्। यो धेरै छोटो भयो।',
  'Loading voice message': 'आवाज सन्देश लोड हुँदैछ',
  'Pause voice message': 'आवाज सन्देश रोक्नुहोस्',
  'Play voice message': 'आवाज सन्देश सुन्नुहोस्',
  'Could not play this voice message.': 'यो आवाज सन्देश सुन्न सकिएन।',
  'Voice message': 'आवाज सन्देश',
  'Discard unsent attachment?': 'नपठाइएको एटेचमेन्ट हटाउने?',
  'Discard unsent photo': 'नपठाइएको फोटो हटाउनुहोस्',
  'Discard unsent voice message': 'नपठाइएको भ्वाइस सन्देश हटाउनुहोस्',
  'This removes only the attachment kept on this screen. It does not delete a message that may already be delivered.': 'यसले यो स्क्रिनमा राखिएको संलग्नक मात्र हटाउँछ। पहिले नै पुगेको हुन सक्ने सन्देश मेटाउँदैन।',
  'Leave chat?': 'बाहिरिने?',
  'Leaving removes unsent text and local retry copies, not messages that may have arrived.': 'बाहिरिँदा नपठाएको पाठ र पुनः पठाउने स्थानीय प्रतिलिपि हट्छन्। पुगिसकेका सन्देश मेटिँदैनन्।',
  'Finish or cancel the recording before leaving.': 'बाहिरिनुअघि रेकर्डिङ पूरा गर्नुहोस् वा रद्द गर्नुहोस्।',
  'Wait for the media picker to close before leaving.': 'बाहिरिनुअघि मिडिया छनोट बन्द हुन पर्खनुहोस्।',
  'Your message is still sending.': 'तपाईंको सन्देश अझै पठाइँदैछ।',
  'Leaving removes local retry copies, not messages that may have arrived.': 'बाहिरिँदा यहाँका प्रतिलिपि हट्छन्। पुगेका सन्देश मेटिँदैनन्।',
  'Text saved on this device.': 'पाठ यस उपकरणमा सुरक्षित भयो।',
  'Saved text': 'सुरक्षित पाठ',
  'No saved text.': 'सुरक्षित पाठ छैन।',
  'Save text': 'पाठ सुरक्षित गर्नुहोस्',
  'Delete saved text': 'सुरक्षित पाठ मेटाउनुहोस्',
  'Copy to composer': 'लेख्ने ठाउँमा प्रतिलिपि गर्नुहोस्',
  'Only unsent text, saved on this device. No automatic sending. Copying or sending keeps the saved copy. Delete it here when finished.': 'नपठाइएको पाठ मात्र यस उपकरणमा सुरक्षित हुन्छ। आफैँ पठाइँदैन। प्रतिलिपि गर्दा वा पठाउँदा सुरक्षित प्रति रहन्छ। सकिएपछि यहाँ मेटाउनुहोस्।',
  'Saved text could not be updated. Your composer has not been cleared. Reopen Saved text to check.': 'सुरक्षित पाठ अद्यावधिक भएन। लेखिरहेको पाठ हटाइएको छैन। जाँच्न सुरक्षित पाठ फेरि खोल्नुहोस्।',
  'Stay here': 'यहीँ रहनुहोस्',
  'Leave': 'बाहिरिनुहोस्',
  'Your attachment is still sending.': 'तपाईंको संलग्नक अझै पठाइँदैछ।',
  'Photo': 'तस्बिर',
  'Photos': 'तस्बिरहरू',
  'Open full screen': 'पूरा स्क्रिनमा खोल्नुहोस्',
  'Photo could not load': 'तस्बिर लोड हुन सकेन',
  'Poll': 'मत सर्वेक्षण',
  'Option': 'विकल्प',
  'Add option': 'विकल्प थप्नुहोस्',
  'Remove poll': 'मत सर्वेक्षण हटाउनुहोस्',
  'Remove vote': 'मत हटाउनुहोस्',
  'vote': 'मत',
  'votes': 'मत',
  'One choice per person. Results show counts, not names.': 'प्रति व्यक्ति एउटा विकल्प। नतिजामा संख्या देखिन्छ, नाम होइन।',
  'Add a question and different, non-empty options.': 'प्रश्न र फरक, खाली नभएका विकल्पहरू राख्नुहोस्।',
  'Could not save your vote. Try again.': 'मत सुरक्षित हुन सकेन। फेरि प्रयास गर्नुहोस्।',
  'No reels yet': 'अहिलेसम्म रिल छैन',
  'Share a short video with your community.': 'आफ्नो समुदायसँग छोटो भिडियो साझा गर्नुहोस्।',
  'Create a reel': 'रिल बनाउनुहोस्',
  'Room title': 'कोठाको नाम',
  'What is your room about?': 'तपाईंको कोठा के विषयमा हो?',
  'No calls yet': 'अहिलेसम्म कल छैन',
  'Start a call from any chat.': 'कुनै पनि च्याटबाट कल सुरु गर्नुहोस्।',
  'No rooms live right now': 'अहिले कुनै कोठा लाइभ छैन',
  'Start one and others can listen in.': 'कोठा सुरु गर्नुहोस् र अरूलाई सुन्न दिनुहोस्।',
  'Incoming video call': 'भिडियो कल आउँदैछ',
  'Incoming voice call': 'भ्वाइस कल आउँदैछ',
  'Accept': 'स्वीकार गर्नुहोस्',
  'Decline': 'अस्वीकार गर्नुहोस्',
  'Could not update the call. Try again.': 'कल अद्यावधिक हुन सकेन। फेरि प्रयास गर्नुहोस्।',
  'No archived chats': 'अभिलेखमा च्याट छैन',
  'Start a conversation': 'कुराकानी सुरु गर्नुहोस्',
  'New group': 'नयाँ समूह',
  'One to one': 'एक जनासँग',
  'Group name': 'समूहको नाम',
  'Search by name or username': 'नाम वा प्रयोगकर्ता नामबाट खोज्नुहोस्',
  'Find someone to chat with': 'कुराकानी गर्न कोही खोज्नुहोस्',
  'Search for a member, then tap them.': 'सदस्य खोज्नुहोस् र छान्नुहोस्।',
  'No matches': 'कुनै नतिजा भेटिएन',
  'Enter a group name.': 'समूहको नाम राख्नुहोस्।',
  'Create group': 'समूह बनाउनुहोस्',
  'Discard this group?': 'यो समूहको मस्यौदा हटाउने?',
  'The name and selected people will be cleared.': 'नाम र छानिएका व्यक्तिहरू हट्नेछन्।',
  'Starting the conversation. Please wait.': 'कुराकानी सुरु हुँदैछ। पर्खनुहोस्।',
  'Could not load members. Try again.': 'सदस्यहरू देखाउन सकेन। फेरि प्रयास गर्नुहोस्।',
  'The chat may already exist. Check Chats before starting it again.': 'च्याट बनिसकेको हुन सक्छ। फेरि सुरु गर्नुअघि च्याटमा हेर्नुहोस्।',
  'Back to Chats': 'च्याटमा फर्कनुहोस्',
  'Choose up to 49 people.': '४९ जनासम्म छान्नुहोस्।',
  'Find someone by name or username.': 'नाम वा प्रयोगकर्ता नामबाट खोज्नुहोस्।',
  'Your people.\nYour stories.': 'आफ्ना मान्छे।\nआफ्ना कथा।',
  'A place for Nepalis, wherever you are.': 'जहाँ भए पनि, नेपालीका लागि आफ्नै ठाउँ।',
  'Share a moment': 'पल बाँड्नुहोस्',
  'Photos, thoughts and short videos.': 'फोटो, विचार र छोटा भिडियो।',
  'Keep the conversation going': 'कुराकानी जारी राख्नुहोस्',
  'Find your people and stay in touch.': 'आफ्ना मान्छे भेट्नुहोस् र सम्पर्कमा रहनुहोस्।',
  'Your community starts with you.': 'तपाईंबाटै सुरु हुन्छ समुदाय।',
  'Make yourself at home': 'आफ्नै ठाउँ सम्झनुहोस्',
  'Welcome back': 'फेरि स्वागत छ',
  'Create your place in the community.': 'समुदायमा आफ्नो ठाउँ बनाउनुहोस्।',
  'Sign in to pick up where you left off.': 'फेरि जोडिन साइन इन गर्नुहोस्।',
  'Share something that matters to you.': 'आफूलाई अर्थपूर्ण लागेको कुरा बाँड्नुहोस्।',
  'Create an account': 'खाता बनाउनुहोस्',
  'I already have an account': 'मेरो खाता छ',
  'Saved': 'सुरक्षित गरिएका',
  'Share': 'सेयर गर्नुहोस्',
  'Profile copied. Paste it anywhere to share.': 'प्रोफाइल कपी भयो। सेयर गर्न जहाँ पनि टाँस्नुहोस्।',
  'You have not posted yet': 'तपाईंले अझै पोस्ट गर्नुभएको छैन',
  'Nothing here yet': 'यहाँ अझै केही छैन',
  'Follow people to fill this tab': 'यो ट्याबमा पोस्ट हेर्न मानिसहरूलाई फलो गर्नुहोस्',
  'Nothing saved yet': 'अझै केही सुरक्षित गरिएको छैन',
  'Open the menu on a post and choose Save. Only you can see this list.': 'पोस्टको मेनु खोलेर सुरक्षित गर्नुहोस् छान्नुहोस्। यो सूची तपाईंले मात्र देख्न सक्नुहुन्छ।',
  'No posts with {tag} yet': '{tag} भएका पोस्ट अझै छैनन्',
  'No posts yet': 'अझै पोस्ट छैन',
  'Create a post': 'पोस्ट बनाउनुहोस्',
  'Posts from the people you follow will appear here.': 'तपाईंले फलो गरेका मान्छेका पोस्ट यहाँ देखिन्छन्।',
  'Find people': 'मान्छे खोज्नुहोस्',
  'A photo, a thought, a little of your day.': 'एउटा फोटो, एउटा विचार, तपाईंको दिनको सानो अंश।',
  'Home': 'गृह',
  'Reels': 'रिल्स',
  'This screen belongs to another signed-in session. Close it and sign in again to continue.': 'यो पर्दा अर्को साइन-इन सत्रको हो। अगाडि बढ्न यसलाई बन्द गरेर फेरि साइन इन गर्नुहोस्।',
  'Chat': 'च्याट',
  'Chats': 'च्याट',
  'Wallet': 'वालेट',
  'Me': 'म',
  'For you': 'तपाईंका लागि',
  'Following': 'फलोइङ',
  'Explore': 'अन्वेषण',
  // Local Discovery proposal. Nepali wording needs owner-language review.
  'Discovery': 'अन्वेषण',
  'Discovery settings': 'अन्वेषणको सेटिङ',
  'Discovery is unavailable. Close this view and open Search again.': 'अन्वेषण उपलब्ध छैन। यो पृष्ठ बन्द गरेर खोजी फेरि खोल्नुहोस्।',
  'Your choice is saved.': 'तपाईंको छनोट सुरक्षित भयो।',
  'Allow this post in Explore': 'यो पोस्ट अन्वेषणमा देखाउन अनुमति दिनुहोस्',
  'Your post can be recommended only after public visibility and review are confirmed. Turning this off removes it from new Explore results, not from your profile or existing public links.': 'सार्वजनिक रूपमा देखिने र समीक्षा पूरा भएको पुष्टि भएपछि मात्र तपाईंको पोस्ट सिफारिस हुन सक्छ। यो बन्द गर्दा पोस्ट अन्वेषणका नयाँ नतिजाबाट हट्छ, तपाईंको प्रोफाइल वा पहिलेका सार्वजनिक लिङ्कबाट होइन।',
  'Public visibility confirmed': 'सार्वजनिक रूपमा देखिने पुष्टि भयो',
  'Public visibility not confirmed': 'सार्वजनिक रूपमा देखिने पुष्टि भएको छैन',
  'Review approved': 'समीक्षाबाट स्वीकृत',
  'Not eligible for recommendations': 'सिफारिसका लागि योग्य छैन',
  'Awaiting review': 'समीक्षाको प्रतीक्षामा',
  'Discovery settings could not be loaded.': 'अन्वेषणको सेटिङ लोड गर्न सकिएन।',
  'Reload these settings before making another change.': 'फेरि परिवर्तन गर्नुअघि यी सेटिङ पुनः लोड गर्नुहोस्।',
  'Your settings are still updating.': 'तपाईंको सेटिङ अझै अद्यावधिक हुँदैछ।',
  'Discard these changes?': 'यी परिवर्तन हटाउने?',
  'Your unsaved Discovery choice will be lost.': 'सुरक्षित नगरिएको अन्वेषणको छनोट हराउनेछ।',
  'Reload': 'पुनः लोड गर्नुहोस्',
  'All': 'सबै',
  'Search': 'खोज्नुहोस्',
  'Push notifications are not set up for iOS yet. Reopening the app will not enable them. Use Activity while Sanjaal is open.': 'iOS मा पुश सूचनाहरू अझै सेटअप भएका छैनन्। एप फेरि खोल्दैमा ती चालु हुँदैनन्। सञ्जाल खुला हुँदा गतिविधि हेर्नुहोस्।',
  'Notifications': 'सूचना',
  'Settings': 'सेटिङ',
  'Sign out': 'साइन आउट',
  'Sign out?': 'साइन आउट गर्ने?',
  'You can sign back in with the same account.': 'उही खाताबाट फेरि साइन इन गर्न सक्नुहुन्छ।',
  'Sign in': 'साइन इन',
  'Create account': 'खाता बनाउनुहोस्',
  'Post': 'पोस्ट',
  'Comments': 'कमेन्ट',
  'Reply': 'जवाफ',
  'Delete': 'मेटाउनुहोस्',
  'Cancel': 'रद्द',
  'Save': 'सुरक्षित',
  'Follow': 'फलो',
  'Unfollow': 'अनफलो',
  'Message': 'सन्देश',
  'Edit profile': 'प्रोफाइल सम्पादन',
  'Posts': 'पोस्ट',
  'Your profile': 'तपाईंको प्रोफाइल',
  'Make your profile yours': 'आफ्नो प्रोफाइल तयार गर्नुहोस्',
  'Add a name or photo so people can recognize you. This is optional.': 'अरूले तपाईंलाई चिन्न सकून् भनेर नाम वा फोटो थप्नुहोस्। यो ऐच्छिक हो।',
  'Add a name or photo': 'नाम वा फोटो थप्नुहोस्',
  'Continue to Sanjaal': 'सञ्जालमा जानुहोस्',
  'You can change your profile later from Edit profile.': 'पछि प्रोफाइल सम्पादनबाट आफ्नो प्रोफाइल बदल्न सक्नुहुन्छ।',
  'Followers': 'फलोअर',
  'This member list is unavailable.': 'यो सदस्य सूची उपलब्ध छैन।',
  'Member list could not be loaded.': 'सदस्य सूची लोड हुन सकेन।',
  'No followers to show': 'देखाउन कुनै फलोअर छैनन्',
  'No followed members to show': 'फलो गरिएका सदस्यहरू छैनन्',
  'Language': 'भाषा',
  'Theme': 'थिम',
  'Dark': 'ब्ल्याक',
  'Light': 'उज्यालो',
  'System': 'सिस्टम',
  'Report': 'रिपोर्ट',
  'Block': 'ब्लक',
  'This member is blocked.': 'यो सदस्य ब्लक गरिएको छ।',
  'Welcome to Sanjaal': 'सञ्जालमा स्वागत छ',
  'Get started': 'सुरु गरौं',
  'Next': 'अर्को',
  'Skip': 'छोड्नुहोस्',
  'now': 'अहिले',
  'Share with your community': 'आफ्नो समुदायसँग साझा गर्नुहोस्',
  'Your Nepali community': 'तपाईंको नेपाली समुदाय',
  'Blocked people': 'ब्लक गरिएका व्यक्तिहरू',
  'About, privacy and terms': 'हाम्रोबारे, गोपनीयता र सर्त',
  'Coin wallet': 'सिक्का वालेट',
  'New chat': 'नयाँ च्याट',
  'Add coins': 'सिक्का थप्नुहोस्',
  'Balance': 'मौज्दात',
  'Calls': 'कल',
  'Gift': 'उपहार',
  'Original audio': 'मौलिक अडियो',
  'Could not confirm that this room ended. It may still be live. Return to rooms to check. No automatic retry was made.': 'कोठा अन्त्य भएको पुष्टि गर्न सकिएन। अझै लाइभ हुन सक्छ। जाँच गर्न कोठाहरूमा फर्कनुहोस्। स्वचालित रूपमा फेरि प्रयास गरिएको छैन।',
  'This room has changed. Close it and reopen the room.': 'यो कोठा परिवर्तन भएको छ। बन्द गरेर फेरि खोल्नुहोस्।',
  'Could not confirm this reaction. Refresh to check.': 'प्रतिक्रिया पुष्टि गर्न सकिएन। जाँच गर्न रिफ्रेस गर्नुहोस्।',
  'Ending room...': 'कोठा अन्त्य गर्दै...',
  'Could not confirm this room action. It may have reached others. No automatic retry was made.': 'यो कार्य पुष्टि गर्न सकिएन। अरूलाई पुगेको हुन सक्छ। स्वचालित रूपमा फेरि प्रयास गरिएको छैन।',
  'Gifts for @{u}': '@{u} का लागि उपहार',
  'Gift sending is unavailable. No coins will be spent here. You can still view gifts and your balance.': 'उपहार पठाउन उपलब्ध छैन। यहाँ सिक्का खर्च हुँदैन। उपहार र आफ्नो मौज्दात हेर्न सक्नुहुन्छ।',
  'Go live': 'लाइभ जानुहोस्',
  'Let speak': 'बोल्न दिनुहोस्',
  'Live rooms': 'लाइभ कोठा',
  'Move to listeners': 'श्रोतामा सार्नुहोस्',
  'End': 'अन्त्य',
  'Dismiss': 'हटाउनुहोस्',
  'Back': 'पछाडि',
  'Copy': 'कपी',
  'Waking Sanjaal up': 'सञ्जाल जगाउँदै',
  'Our server rests when it is quiet. This can take up to a minute.': 'हाम्रो सर्भर शान्त हुँदा आराम गर्छ। यसले एक मिनेटसम्म लाग्न सक्छ।',
  'Could not restore your sign-in. Try again.': 'तपाईंको साइन इन फेरि खोल्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Your account has not been opened. Check your connection and try again.': 'तपाईंको खाता खोलिएको छैन। इन्टरनेट जाँचेर फेरि प्रयास गर्नुहोस्।',
  'Video preview unavailable': 'भिडियोको पूर्वावलोकन उपलब्ध छैन',
  'Stories could not be loaded.': 'स्टोरीहरू लोड हुन सकेनन्।',
    'Try again': 'फेरि प्रयास गर्नुहोस्',
  'Refresh': 'रिफ्रेस',
  'Send': 'पठाउनुहोस्',
  'Send coins': 'सिक्का पठाउनुहोस्',
  'Start': 'सुरु',
  'Unblock': 'अनब्लक',
  'New post': 'नयाँ पोस्ट',
  'Contact us': 'सम्पर्क गर्नुहोस्',
  'About Sanjaal': 'सञ्जालको बारेमा',
  'A post was shared here. It is no longer available.': 'यहाँ एउटा पोस्ट सेयर गरिएको थियो। यो अब उपलब्ध छैन।',
  'Add': 'थप्नुहोस्',
  'Add people': 'मानिसहरू थप्नुहोस्',
  'Camera access is off. Turn it on in Settings to take photos or videos.': 'क्यामेरा अनुमति बन्द छ। फोटो वा भिडियो खिच्न सेटिङमा गएर खोल्नुहोस्।',
  'Checking earlier uploads...': 'अघिल्ला अपलोड जाँच्दै...',
  'Continue': 'जारी राख्नुहोस्',
  'Could not open the camera or photos. Try again.': 'क्यामेरा वा तस्बिर खोल्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Create': 'बनाउनुहोस्',
  'Delete this story?': 'यो स्टोरी मेटाउने?',
  'Group info': 'समूहको जानकारी',
  'Keep': 'राख्नुहोस्',
  "You will not see each other's posts and they cannot follow you.": "तपाईंहरूले एकअर्काका पोस्ट देख्नुहुने छैन र उनीहरूले तपाईंलाई फलो गर्न सक्दैनन्।",
  "Video could not load": "भिडियो लोड हुन सकेन",
  "Delete post?": "पोस्ट मेटाउने?",
  "Send a gift": "उपहार पठाउनुहोस्",
  "On stage": "मञ्चमा",
  "Send message": "सन्देश पठाउनुहोस्",
  "End call": "कल समाप्त गर्नुहोस्",
  'Leave group': 'समूहबाट बाहिरिनुहोस्',
  'Say hello.': 'नमस्ते भन्नुहोस्।',
  'Local draft': 'स्थानीय मस्यौदा',
  'This editor belongs to another signed-in session. Close it and sign in again to continue.': 'यो सम्पादक अर्को साइन इन गरिएको सत्रको हो। यसलाई बन्द गरेर फेरि साइन इन गर्नुहोस्।',
  'Local draft. Posting is manual. The saved copy stays in Drafts until you delete it.': 'स्थानीय मस्यौदा। पोस्ट आफैँ गर्नुपर्छ। सुरक्षित प्रति तपाईंले नमेटेसम्म मस्यौदामा रहन्छ।',
  'Posts as a reel': 'रिलका रूपमा पोस्ट हुन्छ',
  'Remove media': 'मिडिया हटाउनुहोस्',
  'Nobody is speaking yet.': 'अहिलेसम्म कोही बोलिरहेको छैन।',
  '{n} members': '{n} जना सदस्य',
  '{n} coins': '{n} सिक्का',
  '{n} in the room': 'कोठामा {n} जना',
  '{from} sent a {name}': '{from} ले {name} पठाउनुभयो',
  'Tap to retry': 'फेरि प्रयास गर्न थिच्नुहोस्',
  'Make this person the owner?': 'यी व्यक्तिलाई मालिक बनाउने?',
  'Make owner': 'मालिक बनाउनुहोस्',
  'There are no other members to remove.': 'हटाउन अरू कुनै सदस्य छैनन्।',
  'Delivery unconfirmed. Retrying is unavailable here.': 'डेलिभरी पुष्टि भएन। यहाँ फेरि पठाउन सकिँदैन।',
  'Access unavailable': 'पहुँच उपलब्ध छैन',
  'Could not load group members. Try again.': 'समूहका सदस्य लोड गर्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'Loading group members...': 'समूहका सदस्य लोड हुँदै छन्...',
  'Manage members': 'सदस्यहरू व्यवस्थापन',
  'Remove member?': 'सदस्य हटाउने?',
  'They will lose access to this group until someone adds them again. Messages and copies already received are not erased.': 'फेरि नथपिएसम्म उहाँले यो समूह खोल्न वा सन्देश पठाउन सक्नुहुन्न। पहिलेका सन्देश र प्राप्त प्रतिलिपि मेटिँदैनन्।',
  'Member removed. Their earlier messages have not been deleted.': 'सदस्य हटाइयो। उहाँका पहिलेका सन्देश मेटिएका छैनन्।',
  'Member management is not available on this server.': 'यो सर्भरमा सदस्य व्यवस्थापन उपलब्ध छैन।',
  'Removing member...': 'सदस्य हटाइँदै छ...',
  'Choose a member to remove. Removing someone does not erase messages or copies already received.': 'हटाउने सदस्य छान्नुहोस्। कसैलाई हटाउँदा सन्देश वा पहिले प्राप्त प्रतिलिपि मेटिँदैनन्।',
  'Only the current owner can remove another member.': 'हालको मालिकले मात्र अर्को सदस्य हटाउन सक्नुहुन्छ।',
  'This group is no longer available to you. You cannot load or send messages here.': 'यो समूह अब तपाईंलाई उपलब्ध छैन। यहाँ सन्देश लोड गर्न वा पठाउन सक्नुहुन्न।',
  'Go back to Chats and reopen the group if you are added again.': 'च्याटमा फर्कनुहोस् र फेरि थपिएमा समूह खोल्नुहोस्।',
  'Already shown messages and unsent drafts stay on this screen until you leave.': 'पहिले देखाइएका सन्देश र नपठाइएका ड्राफ्ट तपाईं बाहिर निस्किएसम्म यही स्क्रिनमा रहन्छन्।',
  'Unsent message': 'नपठाइएको सन्देश',
  'Group ownership': 'समूहको स्वामित्व',
  'Current owner': 'हालको मालिक',
  'Reload group': 'समूह फेरि लोड गर्नुहोस्',
  'Make owner?': 'मालिक बनाउने?',
  'They will be able to rename this group and choose its next owner. You will stay in the group as a member.': 'उहाँले समूहको नाम बदल्न र अर्को मालिक छान्न सक्नुहुनेछ। तपाईं समूहको सदस्य रहनुहुनेछ।',
  'Ownership transferred. You are still a group member.': 'स्वामित्व हस्तान्तरण भयो। तपाईं अझै समूहको सदस्य हुनुहुन्छ।',
  'Could not load group ownership. Try again.': 'समूहको स्वामित्व लोड गर्न सकिएन। फेरि प्रयास गर्नुहोस्।',
  'The result could not be confirmed. Reload the group before choosing again.': 'नतिजा पुष्टि हुन सकेन। फेरि छान्नुअघि समूह फेरि लोड गर्नुहोस्।',
  'This group view has changed. Close it and open the group again.': 'समूहको यो दृश्य बदलिएको छ। यसलाई बन्द गरेर समूह फेरि खोल्नुहोस्।',
  'Group ownership changes are not available on this server.': 'यो सर्भरमा समूहको स्वामित्व बदल्ने सुविधा उपलब्ध छैन।',
  'Changing group owner...': 'समूहको मालिक बदलिँदै छ...',
  'Loading group ownership...': 'समूहको स्वामित्व लोड हुँदै छ...',
  'Choose another current member to become the owner. This does not remove anyone from the group.': 'मालिक बनाउन हालको अर्को सदस्य छान्नुहोस्। यसले कसैलाई समूहबाट हटाउँदैन।',
  'Only the current owner can choose the next owner.': 'हालको मालिकले मात्र अर्को मालिक छान्न सक्नुहुन्छ।',
  'Add another person before choosing a new owner.': 'नयाँ मालिक छान्नुअघि अर्को व्यक्ति थप्नुहोस्।',

  'You become a member. Only the owner can rename the group, remove people and hand it over.': 'तपाईं सदस्य बन्नुहुनेछ। समूहको नाम फेर्न, मानिस हटाउन र समूह हस्तान्तरण गर्न मालिकले मात्र सक्छ।',
  'Remove this person?': 'यी व्यक्तिलाई हटाउने?',
  'Remove from group': 'समूहबाट हटाउनुहोस्',
  'Remove': 'हटाउनुहोस्',
  "They will stop getting this group's messages. Someone has to add them again to rejoin.": 'उनीहरूले यो समूहका सन्देश पाउन छाड्नेछन्। फेरि जोडिन कसैले उनीहरूलाई थप्नुपर्छ।',
  'Leave this group?': 'यो समूहबाट बाहिरिने?',
  'Member': 'सदस्य',
  'New members see messages from when they join, not earlier ones.': 'नयाँ सदस्यले जोडिएपछिका सन्देश मात्र देख्छन्, अघिका देख्दैनन्।',
  'No connection. Some things may be out of date.': 'इन्टरनेट छैन। केही कुरा पुराना हुन सक्छन्।',
  'No views yet': 'अहिलेसम्म कसैले हेरेको छैन',
  'Photo access is off. Turn it on in Settings to choose photos or videos.': 'फोटो अनुमति बन्द छ। फोटो वा भिडियो छान्न सेटिङमा गएर खोल्नुहोस्।',
  'Photos or a text update': 'तस्बिर वा लेखिएको अपडेट',
  'Reel': 'रिल',
  'likes': 'मन पराइयो',
  'Menu': 'मेनु',
  'Room': 'रुम',
  'Drafts': 'मस्यौदा',
  'Start a live voice room': 'लाइभ भ्वाइस रुम सुरु गर्नुहोस्',
  'Your unfinished posts': 'तपाईंका अधुरा पोस्टहरू',
  'Remove from saved': 'सुरक्षित गरिएकामध्येबाट हटाउनुहोस्',
  'Removed from saved': 'सुरक्षित गरिएकामध्येबाट हटाइयो',
  'Only the owner can add people': 'मालिकले मात्र मानिसहरू थप्न सक्छन्',
  'Owner': 'मालिक',
  'Rename group': 'समूहको नाम बदल्नुहोस्',
  'Retry': 'फेरि प्रयास गर्नुहोस्',
  'Sent to': 'पठाइयो',
  'Share to chat': 'च्याटमा सेयर गर्नुहोस्',
  'Short video': 'छोटो भिडियो',
  'Story': 'स्टोरी',
  'Usernames, separated by commas': 'प्रयोगकर्तानाम, अल्पविरामले छुट्याएर',
  'Video call': 'भिडियो कल',
  'Voice call': 'भ्वाइस कल',
  'You have no chats yet. Start one from Chats.': 'तपाईंसँग अहिलेसम्म कुनै च्याट छैन। च्याटबाट सुरु गर्नुहोस्।',
  'You will stop getting its messages. Someone has to add you again to rejoin.': 'तपाईंले यसका सन्देश पाउन छाड्नुहुनेछ। फेरि जोडिन कसैले तपाईंलाई थप्नुपर्छ।',
  'Group details could not be loaded. Try again.': 'समूहको विवरण लोड हुन सकेन। फेरि प्रयास गर्नुहोस्।',
  'You': 'तपाईं',
  'Search members': 'सदस्य खोज्नुहोस्',
  'No members to show.': 'देखाउन सदस्य छैनन्।',
  'Members': 'सदस्यहरू',
  'Group photo': 'समूहको फोटो',
  '{n} on the call': 'कलमा {n} जना',
  'Microphone muted': 'माइक्रोफोन बन्द छ',
  'A gift costs coins from your wallet.': 'उपहारको मूल्य तपाईंको वालेटका सिक्काबाट तिरिन्छ।',
  'Not enough coins': 'पर्याप्त सिक्का छैन',
  'No gifts to show right now.': 'अहिले देखाउन उपहार छैनन्।',
  'Used for everything you see in the app.': 'एपमा देखिने सबै कुराको लागि प्रयोग हुन्छ।',
  'Add from contacts': 'सम्पर्कबाट थप्नुहोस्',
  'Contacts are not available on this device. Add people by username instead.': 'यो यन्त्रमा सम्पर्क उपलब्ध छैन। प्रयोगकर्ता नामबाट मानिस थप्नुहोस्।',
  'Matching a contact to an account is not available yet, so nothing was sent. Ask them for their username and add it below.': 'सम्पर्कलाई खातासँग मिलाउने सुविधा अझै उपलब्ध छैन, त्यसैले केही पठाइएन। उनीहरूको प्रयोगकर्ता नाम सोधेर तल थप्नुहोस्।',
  'Your balance: {n} coins': 'तपाईंको ब्यालेन्स: {n} सिक्का',
  'Call duration': 'कलको अवधि',
  'Use speaker': 'स्पिकर प्रयोग गर्नुहोस्',
  'Use earpiece': 'इयरपिस प्रयोग गर्नुहोस्',
};

const _neDigits = ['०', '१', '२', '३', '४', '५', '६', '७', '८', '९'];

/// Counts, dates and times in the reader's digits: Devanagari in Nepali,
/// ASCII everywhere else. Text without digits is returned unchanged.
String n_(String value) {
  if (prefs.lang != 'ne') return value;
  return value.replaceAllMapped(RegExp('[0-9]'), (m) => _neDigits[int.parse(m[0]!)]);
}

/// Translates a template with {name} placeholders, then fills them in.
String tf_(String en, Map<String, Object?> args) {
  var s = t_(en);
  args.forEach((k, v) => s = s.replaceAll('{$k}', n_('$v')));
  return s;
}

/// Translates a UI string into the chosen language. Falls back to English.
String t_(String en) => prefs.lang == 'ne' ? (_ne[en] ?? en) : en;

const _tones = [Color(0xFF24405F), Color(0xFF6B3A2E), Color(0xFF3F5B45), Color(0xFF5A3E6B), Color(0xFF7A5A1E), Color(0xFF2F5961)];

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.user, this.radius = 20});
  final Map<String, dynamic>? user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final url = user?['avatar_url'] as String?;
    final name = (user?['username'] ?? user?['name'] ?? '?').toString();
    final letter = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: _tones[name.hashCode.abs() % _tones.length],
      foregroundImage: url == null ? null : ResizeImage(NetworkImage(url), width: (radius * 2 * 3).round(), policy: ResizeImagePolicy.fit),
      // A missing remote avatar keeps the existing initials fallback. The
      // optional decoration image must not become an unhandled page error.
      onForegroundImageError: url == null ? null : (Object _, StackTrace? _) {},
      child: Text(letter, style: TextStyle(fontSize: radius * 0.9, color: Colors.white, fontWeight: FontWeight.w700)),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.hint, this.action});
  final PhData icon;
  final String title;
  final String? hint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 56),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 68, height: 68, alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: s.colorScheme.surfaceContainerHigh),
            child: PhIcon(icon, size: 30, color: s.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: s.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w700)),
          if (hint != null) ...[
            const SizedBox(height: 8),
            Text(hint!, textAlign: TextAlign.center, style: s.textTheme.bodyMedium?.copyWith(color: s.colorScheme.outline)),
          ],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ]),
      ),
    );
  }
}

/// v4 brand: the knot mark (three-node weave, "sanjaal" = network), white on
/// crimson, approved as icon option 2. Original artwork, drawn in code.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 72});
  final double size;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.23),
        color: brandRed,
      ),
      child: CustomPaint(painter: _KnotPainter(const Color(0xFFF4F1EA))),
    );
  }
}

class _KnotPainter extends CustomPainter {
  const _KnotPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 72;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9 * k
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(36 * k, 14 * k)
      ..lineTo(56 * k, 50 * k)
      ..lineTo(16 * k, 50 * k)
      ..close();
    canvas.drawPath(path, stroke);
    final dot = Paint()..color = color;
    canvas.drawCircle(Offset(36 * k, 14 * k), 7.5 * k, dot);
    canvas.drawCircle(Offset(56 * k, 50 * k), 7.5 * k, dot);
    canvas.drawCircle(Offset(16 * k, 50 * k), 7.5 * k, dot);
  }
  @override
  bool shouldRepaint(_KnotPainter old) => old.color != color;
}

/// v4 wordmark, direction A: bold lowercase, tight tracking, single accent.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 26, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    return Text('sanjaal', style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.5 * (size / 26),
      height: 1,
      color: color ?? Theme.of(context).colorScheme.primary,
    ));
  }
}

/// Opens a picture full screen with pinch zoom.
void openImage(BuildContext context, String url, {Map<String, String>? headers}) {
  if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;
  Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PhotoViewer(urls: [url], headers: headers),
  ));
}

/// Retained read results stay usable while an explicit recovery action is shown.
class RefreshReadNotice extends StatelessWidget {
  const RefreshReadNotice({super.key,required this.onRetry});
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context)=>Material(color:Theme.of(context).colorScheme.surfaceContainerHigh,child:Padding(
    padding:const EdgeInsets.symmetric(horizontal:16,vertical:8),child:SizedBox(width:double.infinity,child:Wrap(spacing:12,runSpacing:4,alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,children:[
      Text(t_('Could not refresh.'),style:TextStyle(color:Theme.of(context).colorScheme.onSurface)),
      TextButton(style:TextButton.styleFrom(backgroundColor:Theme.of(context).colorScheme.primary.withValues(alpha:.2),foregroundColor:Theme.of(context).colorScheme.primary,side:BorderSide(color:Theme.of(context).colorScheme.primary,width:1.5),shape:const StadiumBorder(),padding:const EdgeInsets.symmetric(horizontal:16,vertical:0)),onPressed:onRetry,child:Text(t_('Try again'))),
    ])),
  ));
}
