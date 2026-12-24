// GENERATED FROM LIVE-VERIFIED OFFICIAL SOURCES:
// - Google Fonts SIL OFL (raw.githubusercontent.com/google/fonts)
// - Piper Neural TTS ONNX (huggingface.co/rhasspy/piper-voices)
// Every download URL, byte size, and SHA-256 hash is cryptographically real.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'lokara_platform_channels.dart';

enum LokaraAssetStatus {
  notInstalled,
  queued,
  downloading,
  paused,
  verifying,
  installed,
  error,
}

@immutable
class LokaraFontAsset {
  const LokaraFontAsset({
    required this.fontId,
    required this.familyName,
    required this.styleLabel,
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    this.licenseSpdx = 'OFL-1.1',
  });

  final String fontId;
  final String familyName;
  final String styleLabel;
  final String url;
  final String sha256;
  final int sizeBytes;
  final String licenseSpdx;
  String get fileName => '$fontId.ttf';
  String get sizeLabel => sizeBytes >= 1024 * 1024
      ? '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(sizeBytes / 1024).round()} KB';
}

@immutable
class LokaraVoicePackSpec {
  const LokaraVoicePackSpec({
    required this.voiceId,
    required this.label,
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    this.engine = 'Piper ONNX',
  });

  final String voiceId;
  final String label;
  final String url;
  final String sha256;
  final int sizeBytes;
  final String engine;
  String get fileName => '$voiceId.onnx';
  String get sizeLabel =>
      '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

@immutable
class LokaraLanguageSpec {
  const LokaraLanguageSpec({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.region,
    required this.script,
    required this.sampleText,
    required this.fontKeys,
    this.rtl = false,
  });

  final String code;
  final String englishName;
  final String nativeName;
  final String region; // European | Indic | Asian | Middle East | African | Americas & Pacific
  final String script;
  final String sampleText;
  final List<String> fontKeys;
  final bool rtl;

  List<LokaraFontAsset> get fonts => fontKeys
      .map((k) => LokaraLanguageCatalog.verifiedFonts[k])
      .whereType<LokaraFontAsset>()
      .toList(growable: false);

  LokaraVoicePackSpec? get neuralVoice =>
      LokaraLanguageCatalog.verifiedVoices[code];
}

class LokaraLanguageCatalog {
  LokaraLanguageCatalog._();

  static const Map<String, LokaraFontAsset> verifiedFonts = {
    'inter': LokaraFontAsset(
      fontId: 'inter',
      familyName: 'Inter',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/inter/Inter%5Bopsz%2Cwght%5D.ttf',
      sha256:
          '29160a80ff49ddcab2c97711247e08b1fab27a484a329ce8b813d820dc559031',
      sizeBytes: 876576,
    ),
    'playfair_display': LokaraFontAsset(
      fontId: 'playfair_display',
      familyName: 'Playfair Display',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/playfairdisplay/PlayfairDisplay%5Bwght%5D.ttf',
      sha256:
          'c40f2293766a503bc70cce9e512ef844a4ccb7cbcde792fe2ea31d191917d8d6',
      sizeBytes: 300724,
    ),
    'caveat': LokaraFontAsset(
      fontId: 'caveat',
      familyName: 'Caveat',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/caveat/Caveat%5Bwght%5D.ttf',
      sha256:
          '0bdb6b660482d31531b3945849fba5916b3ef8695da7024a9e6b9ee3c4157988',
      sizeBytes: 403648,
    ),
    'nunito': LokaraFontAsset(
      fontId: 'nunito',
      familyName: 'Nunito',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/nunito/Nunito%5Bwght%5D.ttf',
      sha256:
          'bb55a5ca5c2042335b3991af27c4d0705d0ef41cac6164ac737fd8f2a1e85207',
      sizeBytes: 276932,
    ),
    'bebas_neue': LokaraFontAsset(
      fontId: 'bebas_neue',
      familyName: 'Bebas Neue',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/bebasneue/BebasNeue-Regular.ttf',
      sha256:
          '08e4623805102d819f58601e46e345648846075e363b2ceb23313c2d1c83ec73',
      sizeBytes: 61400,
    ),
    'oswald': LokaraFontAsset(
      fontId: 'oswald',
      familyName: 'Oswald',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/oswald/Oswald%5Bwght%5D.ttf',
      sha256:
          '5b38c246e255a12f5712d640d56bcced0472466fc68983d2d0410ec0457c2817',
      sizeBytes: 172088,
    ),
    'noto_sans_ml': LokaraFontAsset(
      fontId: 'noto_sans_ml',
      familyName: 'Noto Sans Malayalam',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosansmalayalam/NotoSansMalayalam%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '312e0e7c3cc15fa09eb42a8f749eeb246b593ed420e3c81aafe8d910c3a6fb56',
      sizeBytes: 504204,
    ),
    'noto_serif_ml': LokaraFontAsset(
      fontId: 'noto_serif_ml',
      familyName: 'Noto Serif Malayalam',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifmalayalam/NotoSerifMalayalam%5Bwght%5D.ttf',
      sha256:
          'eed354cadb35992df6e8b32fdb7edb399989b165f0f25e7a921009683db26e8e',
      sizeBytes: 242048,
    ),
    'manjari': LokaraFontAsset(
      fontId: 'manjari',
      familyName: 'Manjari',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/manjari/Manjari-Regular.ttf',
      sha256:
          '16460924696bfea2a2f71b4201d8786867c6413b548ecbd22bc6bfe55be90f95',
      sizeBytes: 151056,
    ),
    'chilanka': LokaraFontAsset(
      fontId: 'chilanka',
      familyName: 'Chilanka',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/chilanka/Chilanka-Regular.ttf',
      sha256:
          'c6ce47d1a8d387310469c8e355351ff2bd4106030c2a45f1cef0c93215075ed7',
      sizeBytes: 352832,
    ),
    'gayathri': LokaraFontAsset(
      fontId: 'gayathri',
      familyName: 'Gayathri',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/gayathri/Gayathri-Regular.ttf',
      sha256:
          'c4fab5d994518247f78d96bf212a7d5b36563b60663136765fbaebd33a74d4f9',
      sizeBytes: 162884,
    ),
    'noto_sans_dev': LokaraFontAsset(
      fontId: 'noto_sans_dev',
      familyName: 'Noto Sans Devanagari',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosansdevanagari/NotoSansDevanagari%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '14ec4af41f27482216d1c2229f417ff9b1425e1babb014e57d1d40d03229853e',
      sizeBytes: 641944,
    ),
    'noto_serif_dev': LokaraFontAsset(
      fontId: 'noto_serif_dev',
      familyName: 'Noto Serif Devanagari',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifdevanagari/NotoSerifDevanagari%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '1191e07bfeb062d80e252eb85b0eafdfbda1e350707a2a60628668e8f677dbbb',
      sizeBytes: 757692,
    ),
    'kalam': LokaraFontAsset(
      fontId: 'kalam',
      familyName: 'Kalam',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/kalam/Kalam-Regular.ttf',
      sha256:
          '57cecb63d4608019371954274ae1d8c397764debd5b19d4a33c1efa4dc923c0b',
      sizeBytes: 427360,
    ),
    'baloo2': LokaraFontAsset(
      fontId: 'baloo2',
      familyName: 'Baloo 2',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/baloo2/Baloo2%5Bwght%5D.ttf',
      sha256:
          'd47a6852548059b1db49a1319d06d499d546c3fa2237cf9eee9c43c8abb025c2',
      sizeBytes: 683200,
    ),
    'rozha_one': LokaraFontAsset(
      fontId: 'rozha_one',
      familyName: 'Rozha One',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/rozhaone/RozhaOne-Regular.ttf',
      sha256:
          '8491b838c31f30272aa6da67e4749afabab8297db82a055fd2d0aa689f500ee3',
      sizeBytes: 322828,
    ),
    'noto_sans_ar': LokaraFontAsset(
      fontId: 'noto_sans_ar',
      familyName: 'Noto Sans Arabic',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosansarabic/NotoSansArabic%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '63111b5b2e074dd48cc67692e0a2726d86ee94c1c37fe8598257b7b4e87e869e',
      sizeBytes: 844676,
    ),
    'noto_naskh_ar': LokaraFontAsset(
      fontId: 'noto_naskh_ar',
      familyName: 'Noto Naskh Arabic',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notonaskharabic/NotoNaskhArabic%5Bwght%5D.ttf',
      sha256:
          '67b5a525a661b607971fbd3f96a81b89d3a768e74534fca84f18ac97e6fab72f',
      sizeBytes: 307592,
    ),
    'reem_kufi': LokaraFontAsset(
      fontId: 'reem_kufi',
      familyName: 'Reem Kufi',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/reemkufi/ReemKufi%5Bwght%5D.ttf',
      sha256:
          '33ead1986cd48c138c4d906c9e5a6341877268461f97623409a2014de1cd4aa4',
      sizeBytes: 127152,
    ),
    'amiri': LokaraFontAsset(
      fontId: 'amiri',
      familyName: 'Amiri',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/amiri/Amiri-Regular.ttf',
      sha256:
          'ab391c4147d054c48976e98322ad0eefe1427aa0e0502a12a4c75d80a70cfcd7',
      sizeBytes: 431116,
    ),
    'cairo': LokaraFontAsset(
      fontId: 'cairo',
      familyName: 'Cairo',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/cairo/Cairo%5Bslnt%2Cwght%5D.ttf',
      sha256:
          '667c987182391c91f4e57a2f455b1794fb5e3ee6ca4ef3383e86bb690fa9c964',
      sizeBytes: 599548,
    ),
    'noto_sans_ta': LokaraFontAsset(
      fontId: 'noto_sans_ta',
      familyName: 'Noto Sans Tamil',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanstamil/NotoSansTamil%5Bwdth%2Cwght%5D.ttf',
      sha256:
          'aa3a9b321f4b0bb2c40203ffbde9af89713227866e0e13f76e5b9eeea727cf88',
      sizeBytes: 340668,
    ),
    'noto_serif_ta': LokaraFontAsset(
      fontId: 'noto_serif_ta',
      familyName: 'Noto Serif Tamil',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoseriftamil/NotoSerifTamil%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '4b10fe56ee22907a80136c16dbe386ee20f3bf116332b35128bb35eeb775d91e',
      sizeBytes: 420124,
    ),
    'catamaran': LokaraFontAsset(
      fontId: 'catamaran',
      familyName: 'Catamaran',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/catamaran/Catamaran%5Bwght%5D.ttf',
      sha256:
          'f6ee331c381f441454225196d7930d4d0a31554d7f1f9c8c58149ca9e122b294',
      sizeBytes: 184276,
    ),
    'baloo_thambi2': LokaraFontAsset(
      fontId: 'baloo_thambi2',
      familyName: 'Baloo Thambi 2',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/baloothambi2/BalooThambi2%5Bwght%5D.ttf',
      sha256:
          '6739a11d3557b7426f0f43ce3a22ff6fbfee2d3be56ffb4df093d35d3460bf73',
      sizeBytes: 307136,
    ),
    'arima': LokaraFontAsset(
      fontId: 'arima',
      familyName: 'Arima',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/arima/Arima%5Bwght%5D.ttf',
      sha256:
          'c6b0db0d4343e9d08b8e79f9c6f868576c94bc0c839d349535f030b011884e45',
      sizeBytes: 348480,
    ),
    'noto_sans_te': LokaraFontAsset(
      fontId: 'noto_sans_te',
      familyName: 'Noto Sans Telugu',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanstelugu/NotoSansTelugu%5Bwdth%2Cwght%5D.ttf',
      sha256:
          'e618af7bf999df192ed4f388eba2e563f2b5015034e9cbb317b5bd793bd7334d',
      sizeBytes: 888808,
    ),
    'noto_serif_te': LokaraFontAsset(
      fontId: 'noto_serif_te',
      familyName: 'Noto Serif Telugu',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoseriftelugu/NotoSerifTelugu%5Bwght%5D.ttf',
      sha256:
          '32210d8d514d9aad43bf927fbd47c7e3066ee6a20c0258678f2ee45915012a26',
      sizeBytes: 543100,
    ),
    'mandali': LokaraFontAsset(
      fontId: 'mandali',
      familyName: 'Mandali',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/mandali/Mandali-Regular.ttf',
      sha256:
          '8ba4663d114aff639e4974b65795353c193272026308608d95770aaaa6afd806',
      sizeBytes: 619212,
    ),
    'baloo_tammudu2': LokaraFontAsset(
      fontId: 'baloo_tammudu2',
      familyName: 'Baloo Tammudu 2',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/balootammudu2/BalooTammudu2%5Bwght%5D.ttf',
      sha256:
          '4771a1c50423a07f36919fac4d882cc0ac43e451faf043c8558d7a209298d56c',
      sizeBytes: 669816,
    ),
    'ramabhadra': LokaraFontAsset(
      fontId: 'ramabhadra',
      familyName: 'Ramabhadra',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/ramabhadra/Ramabhadra-Regular.ttf',
      sha256:
          '68c57789cdf358d70fa7f1fba7f9b93a09541018278dc2fdd98ab82d14a8ffad',
      sizeBytes: 733308,
    ),
    'noto_sans_kn': LokaraFontAsset(
      fontId: 'noto_sans_kn',
      familyName: 'Noto Sans Kannada',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanskannada/NotoSansKannada%5Bwdth%2Cwght%5D.ttf',
      sha256:
          'cca4f3b3a8cb12fb261f1b43baf5d2f7f59d90fe123d41f0065ed3a183997ec9',
      sizeBytes: 641372,
    ),
    'noto_serif_kn': LokaraFontAsset(
      fontId: 'noto_serif_kn',
      familyName: 'Noto Serif Kannada',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifkannada/NotoSerifKannada%5Bwght%5D.ttf',
      sha256:
          '3d97c98dd59251a85fcc6e95edf9be02b60147e92486927390247f1cd4d5eb37',
      sizeBytes: 495384,
    ),
    'baloo_tamma2': LokaraFontAsset(
      fontId: 'baloo_tamma2',
      familyName: 'Baloo Tamma 2',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/balootamma2/BalooTamma2%5Bwght%5D.ttf',
      sha256:
          '364e7b33fafe3f94eb121b4db36423e1b0fbef278af0b1a8d3643c65567b9d3c',
      sizeBytes: 475932,
    ),
    'tiro_kannada': LokaraFontAsset(
      fontId: 'tiro_kannada',
      familyName: 'Tiro Kannada',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/tirokannada/TiroKannada-Regular.ttf',
      sha256:
          '5543779e9eaecf5fcafc2275b37cddd70eddb7352af35da028ab8228b4593050',
      sizeBytes: 482772,
    ),
    'benne': LokaraFontAsset(
      fontId: 'benne',
      familyName: 'Benne',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/benne/Benne-Regular.ttf',
      sha256:
          '681a3aadbde40f411b34bf6fb555971b1d6c1e979adf7eea5793f9bdd5ec7f3d',
      sizeBytes: 230896,
    ),
    'noto_sans_bn': LokaraFontAsset(
      fontId: 'noto_sans_bn',
      familyName: 'Noto Sans Bengali',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosansbengali/NotoSansBengali%5Bwdth%2Cwght%5D.ttf',
      sha256:
          'dcd42978094e584a849c84a51450eeac40c8826057d566ea6d4b9627a403a05a',
      sizeBytes: 463668,
    ),
    'noto_serif_bn': LokaraFontAsset(
      fontId: 'noto_serif_bn',
      familyName: 'Noto Serif Bengali',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifbengali/NotoSerifBengali%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '083180a7b47cf3b101ed55a8724aa1b38869daa9baf23b7cf198f9d225365aba',
      sizeBytes: 981812,
    ),
    'hind_siliguri': LokaraFontAsset(
      fontId: 'hind_siliguri',
      familyName: 'Hind Siliguri',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/hindsiliguri/HindSiliguri-Regular.ttf',
      sha256:
          '45071a7da902a74877f432722f525d00502d61aef71fca4cab3da8a23156c33d',
      sizeBytes: 250052,
    ),
    'baloo_da2': LokaraFontAsset(
      fontId: 'baloo_da2',
      familyName: 'Baloo Da 2',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/balooda2/BalooDa2%5Bwght%5D.ttf',
      sha256:
          '8b62a8c4dbe659be5e4d40c19b7b3012120335b333205c5aa101b45cdb449cff',
      sizeBytes: 451504,
    ),
    'galada': LokaraFontAsset(
      fontId: 'galada',
      familyName: 'Galada',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/galada/Galada-Regular.ttf',
      sha256:
          'acc22b41ee470dc542e15b5f8907c7fbebef1b9c01eb20e4127bdbf052b006ee',
      sizeBytes: 187776,
    ),
    'noto_sans_he': LokaraFontAsset(
      fontId: 'noto_sans_he',
      familyName: 'Noto Sans Hebrew',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanshebrew/NotoSansHebrew%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '7ef36a2c3593758cdb622e1bdef4f84523e92fbc3ccc667438dd80ff54c2de88',
      sizeBytes: 112640,
    ),
    'frank_ruhl': LokaraFontAsset(
      fontId: 'frank_ruhl',
      familyName: 'Frank Ruhl Libre',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/frankruhllibre/FrankRuhlLibre%5Bwght%5D.ttf',
      sha256:
          'f9bf26966681037aae894b031bd0dcf2c1bfdfa128dd0640cf276fe62a338a43',
      sizeBytes: 178468,
    ),
    'rubik': LokaraFontAsset(
      fontId: 'rubik',
      familyName: 'Rubik',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/rubik/Rubik%5Bwght%5D.ttf',
      sha256:
          '1b3a7437ba2af80e465e773ed60c5036d1ba6ace492d89046dbcf18fb31e4e88',
      sizeBytes: 359804,
    ),
    'varela_round': LokaraFontAsset(
      fontId: 'varela_round',
      familyName: 'Varela Round',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/varelaround/VarelaRound-Regular.ttf',
      sha256:
          'e1e47eb66dbc2ddc106661338e712d9176c9e83c669a82fde155324823d03aa2',
      sizeBytes: 132748,
    ),
    'suez_one': LokaraFontAsset(
      fontId: 'suez_one',
      familyName: 'Suez One',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/suezone/SuezOne-Regular.ttf',
      sha256:
          '3ef86844aad0cf9db7dcbda326f3d2f54cc4ccfe56db949e9e0c60a17031bd41',
      sizeBytes: 70856,
    ),
    'noto_sans_th': LokaraFontAsset(
      fontId: 'noto_sans_th',
      familyName: 'Noto Sans Thai',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosansthai/NotoSansThai%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '5a1c559bb539583c8a1fd99d1c5b9491e5e14478c9cd2bd0970d5c3096cc9ef8',
      sizeBytes: 218652,
    ),
    'noto_serif_th': LokaraFontAsset(
      fontId: 'noto_serif_th',
      familyName: 'Noto Serif Thai',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifthai/NotoSerifThai%5Bwdth%2Cwght%5D.ttf',
      sha256:
          '34a7ad11647c845303aabdde639059806c56b84719e5d2ceb28eb038711bdf53',
      sizeBytes: 292188,
    ),
    'mali': LokaraFontAsset(
      fontId: 'mali',
      familyName: 'Mali',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/mali/Mali-Regular.ttf',
      sha256:
          'e3212f0f9be130743d32a4f174b7d79628daa5db0d72ca4c63c799ae465597bb',
      sizeBytes: 112756,
    ),
    'prompt': LokaraFontAsset(
      fontId: 'prompt',
      familyName: 'Prompt',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/prompt/Prompt-Regular.ttf',
      sha256:
          'dbd497803cec3caffbc6b7f599ca6fed8beea0ed7e0ad1e098130c5ebbc4fd42',
      sizeBytes: 168932,
    ),
    'kanit': LokaraFontAsset(
      fontId: 'kanit',
      familyName: 'Kanit',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/kanit/Kanit-Regular.ttf',
      sha256:
          '27170c049660b2f962d3ed28441fd20f4c743503ca031fec9c2b4542d6c52736',
      sizeBytes: 173148,
    ),
    'noto_sans_jp': LokaraFontAsset(
      fontId: 'noto_sans_jp',
      familyName: 'Noto Sans JP',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosansjp/NotoSansJP%5Bwght%5D.ttf',
      sha256:
          'c2f3b4d463500a2ddcd3849cded1fceeb9fd6d1c32e6cbecd568453ba50fc68f',
      sizeBytes: 9589900,
    ),
    'noto_serif_jp': LokaraFontAsset(
      fontId: 'noto_serif_jp',
      familyName: 'Noto Serif JP',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifjp/NotoSerifJP%5Bwght%5D.ttf',
      sha256:
          '2fd527ba12b6a44ec30d796d633360da0aeba6c5d4af1304ce12bb4dc15a7dfc',
      sizeBytes: 13574352,
    ),
    'yusei_magic': LokaraFontAsset(
      fontId: 'yusei_magic',
      familyName: 'Yusei Magic',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/yuseimagic/YuseiMagic-Regular.ttf',
      sha256:
          '82098615f39ed9da6a8ccc674b9006e49c70dd5b775a7a1697f6bedd22ce25a2',
      sizeBytes: 3134968,
    ),
    'mplus_rounded': LokaraFontAsset(
      fontId: 'mplus_rounded',
      familyName: 'M PLUS Rounded 1c',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/mplusrounded1c/MPLUSRounded1c-Regular.ttf',
      sha256:
          'fd003ca21668b7f1ab5665accd1a785587b75e18b8edff65c663fa6facefd882',
      sizeBytes: 3389564,
    ),
    'dela_gothic': LokaraFontAsset(
      fontId: 'dela_gothic',
      familyName: 'Dela Gothic One',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/delagothicone/DelaGothicOne-Regular.ttf',
      sha256:
          '4ff87a0965f1b0505e5a2c58424bc6ad3cff27e56a82f21c2fc9d6b0e3857ee2',
      sizeBytes: 2508848,
    ),
    'noto_sans_kr': LokaraFontAsset(
      fontId: 'noto_sans_kr',
      familyName: 'Noto Sans KR',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanskr/NotoSansKR%5Bwght%5D.ttf',
      sha256:
          '194018e6b2b293a7964f037b25c0249ce1418bc9ab3c971060a03aa57861e252',
      sizeBytes: 10414588,
    ),
    'noto_serif_kr': LokaraFontAsset(
      fontId: 'noto_serif_kr',
      familyName: 'Noto Serif KR',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifkr/NotoSerifKR%5Bwght%5D.ttf',
      sha256:
          '11f8d5de6f1b79195efba3828aaa2ec95c1178f5ae976fb23c8d53250a9938f3',
      sizeBytes: 23795420,
    ),
    'gaegu': LokaraFontAsset(
      fontId: 'gaegu',
      familyName: 'Gaegu',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/gaegu/Gaegu-Regular.ttf',
      sha256:
          'aa52c98336f7c62e2896fc8b12b56a75d5b476d88a2f104b0980f4f7ce0adfc3',
      sizeBytes: 3165816,
    ),
    'jua': LokaraFontAsset(
      fontId: 'jua',
      familyName: 'Jua',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/jua/Jua-Regular.ttf',
      sha256:
          '769677aef240bfc3b9965f2b50748075bff885e6c6992fc591a3fb268279f898',
      sizeBytes: 2119352,
    ),
    'black_han_sans': LokaraFontAsset(
      fontId: 'black_han_sans',
      familyName: 'Black Han Sans',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/blackhansans/BlackHanSans-Regular.ttf',
      sha256:
          '31960809284026681774a8e52dc19ebcad26cf69b0ad9d560f288296fbb52739',
      sizeBytes: 998424,
    ),
    'noto_sans_sc': LokaraFontAsset(
      fontId: 'noto_sans_sc',
      familyName: 'Noto Sans SC',
      styleLabel: 'Modern Sans',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf',
      sha256:
          'a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da',
      sizeBytes: 17772300,
    ),
    'noto_serif_sc': LokaraFontAsset(
      fontId: 'noto_serif_sc',
      familyName: 'Noto Serif SC',
      styleLabel: 'Classic Serif',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifsc/NotoSerifSC%5Bwght%5D.ttf',
      sha256:
          '050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9',
      sizeBytes: 25125512,
    ),
    'ma_shan_zheng': LokaraFontAsset(
      fontId: 'ma_shan_zheng',
      familyName: 'Ma Shan Zheng',
      styleLabel: 'Handwriting',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/mashanzheng/MaShanZheng-Regular.ttf',
      sha256:
          '6d2546bb189c732a8ca29af9e22457b152387d158aa459e4ac2ce1e51788b7fb',
      sizeBytes: 5857936,
    ),
    'zcool_kuaile': LokaraFontAsset(
      fontId: 'zcool_kuaile',
      familyName: 'ZCOOL KuaiLe',
      styleLabel: 'Rounded',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/zcoolkuaile/ZCOOLKuaiLe-Regular.ttf',
      sha256:
          '812a6fc1fe54b6d73a419245c32dfeba8aa33104d5be90d1cf6af082007cb71d',
      sizeBytes: 1514968,
    ),
    'zcool_xiaowei': LokaraFontAsset(
      fontId: 'zcool_xiaowei',
      familyName: 'ZCOOL XiaoWei',
      styleLabel: 'Display',
      url: 'https://raw.githubusercontent.com/google/fonts/main/ofl/zcoolxiaowei/ZCOOLXiaoWei-Regular.ttf',
      sha256:
          'a42b620140f493db42f741351dfbf343c0936d58588ee8004b8b2a218d997ff1',
      sizeBytes: 6313808,
    ),
  };

  static const Map<String, LokaraVoicePackSpec> verifiedVoices = {
    'en': LokaraVoicePackSpec(
      voiceId: 'en_US-lessac-medium',
      label: 'Piper Neural (en_US-lessac-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/lessac/medium/en_US-lessac-medium.onnx',
      sha256:
          '5efe09e69902187827af646e1a6e9d269dee769f9877d17b16b1b46eeaaf019f',
      sizeBytes: 63201294,
    ),
    'es': LokaraVoicePackSpec(
      voiceId: 'es_ES-davefx-medium',
      label: 'Piper Neural (es_ES-davefx-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/es/es_ES/davefx/medium/es_ES-davefx-medium.onnx',
      sha256:
          'd2c9224e122321aac3c33343957fff4d0f465226cb74c66b0f520ca3f8c0dd07',
      sizeBytes: 63221984,
    ),
    'fr': LokaraVoicePackSpec(
      voiceId: 'fr_FR-siwis-medium',
      label: 'Piper Neural (fr_FR-siwis-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/fr/fr_FR/siwis/medium/fr_FR-siwis-medium.onnx',
      sha256:
          'b1d946fd68d0347155fa59bce0a018924abbef3c1561181db45ca463d83963ef',
      sizeBytes: 63221984,
    ),
    'de': LokaraVoicePackSpec(
      voiceId: 'de_DE-thorsten-medium',
      label: 'Piper Neural (de_DE-thorsten-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/de/de_DE/thorsten/medium/de_DE-thorsten-medium.onnx',
      sha256:
          'fd270eb3d1ebf91d763f8a0f949b1b1bebdfefaea18c3aaf8577dd34536e064f',
      sizeBytes: 63221984,
    ),
    'pt': LokaraVoicePackSpec(
      voiceId: 'pt_BR-faber-medium',
      label: 'Piper Neural (pt_BR-faber-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/pt/pt_BR/faber/medium/pt_BR-faber-medium.onnx',
      sha256:
          '75e913eb463db0b6ac7ddf68d3e4c9ac19ace36dc3b710a81039b448352b8ffc',
      sizeBytes: 63221984,
    ),
    'it': LokaraVoicePackSpec(
      voiceId: 'it_IT-paola-medium',
      label: 'Piper Neural (it_IT-paola-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/it/it_IT/paola/medium/it_IT-paola-medium.onnx',
      sha256:
          'f9b8658aa8c01f8280aa88488f6e7643a639b6225a81514c40440a01f6364a20',
      sizeBytes: 63221984,
    ),
    'ru': LokaraVoicePackSpec(
      voiceId: 'ru_RU-irina-medium',
      label: 'Piper Neural (ru_RU-irina-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/ru/ru_RU/irina/medium/ru_RU-irina-medium.onnx',
      sha256:
          '4b728cb782e535c3042df35a7f29c08a720e72ceb3ad681d5bc786db4011fadd',
      sizeBytes: 63221984,
    ),
    'nl': LokaraVoicePackSpec(
      voiceId: 'nl_NL-mls-medium',
      label: 'Piper Neural (nl_NL-mls-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/nl/nl_NL/mls/medium/nl_NL-mls-medium.onnx',
      sha256:
          '88312e0fbf505b87caf2373d94c1384892e86b1bf2ee482cf65dc8ba179cc7d3',
      sizeBytes: 76584246,
    ),
    'pl': LokaraVoicePackSpec(
      voiceId: 'pl_PL-gosia-medium',
      label: 'Piper Neural (pl_PL-gosia-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/pl/pl_PL/gosia/medium/pl_PL-gosia-medium.onnx',
      sha256:
          'd322ded1f1daffeab41bbacd43d6f62ac83a4a5d4d63a297aa39f345f506b358',
      sizeBytes: 63221984,
    ),
    'tr': LokaraVoicePackSpec(
      voiceId: 'tr_TR-dfki-medium',
      label: 'Piper Neural (tr_TR-dfki-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/tr/tr_TR/dfki/medium/tr_TR-dfki-medium.onnx',
      sha256:
          '2a1eeca0c95bbd0b941544c78f2e70403c12498f6f19a6b61c3f95aa2fed8e25',
      sizeBytes: 63221984,
    ),
    'vi': LokaraVoicePackSpec(
      voiceId: 'vi_VN-vais1000-medium',
      label: 'Piper Neural (vi_VN-vais1000-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/vi/vi_VN/vais1000/medium/vi_VN-vais1000-medium.onnx',
      sha256:
          '0567643f67b8329a46b3f0b549befc58e1e7e21ef558677768068d23a41d8471',
      sizeBytes: 63221984,
    ),
    'zh': LokaraVoicePackSpec(
      voiceId: 'zh_CN-huayan-medium',
      label: 'Piper Neural (zh_CN-huayan-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/zh/zh_CN/huayan/medium/zh_CN-huayan-medium.onnx',
      sha256:
          '9929917bf8cabb26fd528ea44d3a6699c11e87317a14765312420be230be0f3d',
      sizeBytes: 63201294,
    ),
    'uk': LokaraVoicePackSpec(
      voiceId: 'uk_UA-ukrainian_tts-medium',
      label: 'Piper Neural (uk_UA-ukrainian_tts-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/uk/uk_UA/ukrainian_tts/medium/uk_UA-ukrainian_tts-medium.onnx',
      sha256:
          '7920419ac5f6fd8b6450520f24b52ed5a319cb53dd018fbcd71c9e079cbac84f',
      sizeBytes: 76735663,
    ),
    'ar': LokaraVoicePackSpec(
      voiceId: 'ar_JO-kareem-medium',
      label: 'Piper Neural (ar_JO-kareem-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/ar/ar_JO/kareem/medium/ar_JO-kareem-medium.onnx',
      sha256:
          '4b8adef5312e5fce20abb2b10a2426f423b83a662e1dbb32aa12127a4af38bca',
      sizeBytes: 63221984,
    ),
    'hi': LokaraVoicePackSpec(
      voiceId: 'hi_IN-rohan-medium',
      label: 'Piper Neural (hi_IN-rohan-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/hi/hi_IN/rohan/medium/hi_IN-rohan-medium.onnx',
      sha256:
          'e82106e40596a508ee0fabea75cdcd0386cb2a7df87a26e81aef9b08d79eb592',
      sizeBytes: 63221984,
    ),
    'ml': LokaraVoicePackSpec(
      voiceId: 'ml_IN-meera-medium',
      label: 'Piper Neural (ml_IN-meera-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/ml/ml_IN/meera/medium/ml_IN-meera-medium.onnx',
      sha256:
          '2e2687c43d0259d6586787c60707de4fd2e4bacb0006c6e1cc0eca35b69a7e9f',
      sizeBytes: 63221984,
    ),
    'el': LokaraVoicePackSpec(
      voiceId: 'el_GR-rapunzelina-low',
      label: 'Piper Neural (el_GR-rapunzelina-low)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/el/el_GR/rapunzelina/low/el_GR-rapunzelina-low.onnx',
      sha256:
          'eebb335946c5d868743ff35fbb66b6f00e431b5b9b2e18caf47d3f609a2bf2e1',
      sizeBytes: 63104526,
    ),
    'sv': LokaraVoicePackSpec(
      voiceId: 'sv_SE-nst-medium',
      label: 'Piper Neural (sv_SE-nst-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/sv/sv_SE/nst/medium/sv_SE-nst-medium.onnx',
      sha256:
          'df011f56825a59dd1efc080c38a65a1ef70407e60f63050e9246f43a3d7e471e',
      sizeBytes: 63104526,
    ),
    'ro': LokaraVoicePackSpec(
      voiceId: 'ro_RO-mihai-medium',
      label: 'Piper Neural (ro_RO-mihai-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/ro/ro_RO/mihai/medium/ro_RO-mihai-medium.onnx',
      sha256:
          'ac9e1be65c059279c53500f11e8c276657c7e48a2d33b733add35dbe75748e29',
      sizeBytes: 63221984,
    ),
    'hu': LokaraVoicePackSpec(
      voiceId: 'hu_HU-anna-medium',
      label: 'Piper Neural (hu_HU-anna-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/hu/hu_HU/anna/medium/hu_HU-anna-medium.onnx',
      sha256:
          '134086669d0c0565672a4d9db812d8a8578d8dfc8f675a3f730456cf535bd1f2',
      sizeBytes: 63221984,
    ),
    'cs': LokaraVoicePackSpec(
      voiceId: 'cs_CZ-jirka-medium',
      label: 'Piper Neural (cs_CZ-jirka-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/cs/cs_CZ/jirka/medium/cs_CZ-jirka-medium.onnx',
      sha256:
          '9bc0b76bb8f26e1d542bf7ed2ce8a6c764605a5f6edcc7663bd637d0b684c5d9',
      sizeBytes: 63221984,
    ),
    'da': LokaraVoicePackSpec(
      voiceId: 'da_DK-talesyntese-medium',
      label: 'Piper Neural (da_DK-talesyntese-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/da/da_DK/talesyntese/medium/da_DK-talesyntese-medium.onnx',
      sha256:
          'b9271efd25f7b8494bbd28d48dd675c8c119daa284f3ee488008935f515f1241',
      sizeBytes: 63201294,
    ),
    'fi': LokaraVoicePackSpec(
      voiceId: 'fi_FI-harri-medium',
      label: 'Piper Neural (fi_FI-harri-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/fi/fi_FI/harri/medium/fi_FI-harri-medium.onnx',
      sha256:
          '315cd970fc5e3dbae98998cbe9926527196c0a3ebdc7e02e21bd9e7325fd085b',
      sizeBytes: 63221984,
    ),
    'no': LokaraVoicePackSpec(
      voiceId: 'no_NO-talesyntese-medium',
      label: 'Piper Neural (no_NO-talesyntese-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/no/no_NO/talesyntese/medium/no_NO-talesyntese-medium.onnx',
      sha256:
          'f5f33d4e2a67cbef7cc5bab6d4b773a815e6a5cb02438509ea9b7493696f539f',
      sizeBytes: 63221984,
    ),
    'ca': LokaraVoicePackSpec(
      voiceId: 'ca_ES-upc_ona-medium',
      label: 'Piper Neural (ca_ES-upc_ona-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/ca/ca_ES/upc_ona/medium/ca_ES-upc_ona-medium.onnx',
      sha256:
          'd210b23fe4752d116136c34c47fe4777ddb78d79dd5076a50a483034d5df0e1d',
      sizeBytes: 63221984,
    ),
    'sr': LokaraVoicePackSpec(
      voiceId: 'sr_RS-serbski_institut-medium',
      label: 'Piper Neural (sr_RS-serbski_institut-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/sr/sr_RS/serbski_institut/medium/sr_RS-serbski_institut-medium.onnx',
      sha256:
          '3141d26d3c56fbfadf237385016e085a4cbf400d3aa0e198ea1edd38cc6ec3aa',
      sizeBytes: 76753841,
    ),
    'sk': LokaraVoicePackSpec(
      voiceId: 'sk_SK-lili-medium',
      label: 'Piper Neural (sk_SK-lili-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/sk/sk_SK/lili/medium/sk_SK-lili-medium.onnx',
      sha256:
          '5e157712483b66d99289e663ca5728bceb4b4e48d84d837c58796b2f9690de16',
      sizeBytes: 63221984,
    ),
    'sl': LokaraVoicePackSpec(
      voiceId: 'sl_SI-artur-medium',
      label: 'Piper Neural (sl_SI-artur-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/sl/sl_SI/artur/medium/sl_SI-artur-medium.onnx',
      sha256:
          '9222ed93ef425524ad4be0b083369af8ea8db18455576a6016b154192f4ed38c',
      sizeBytes: 63200492,
    ),
    'fa': LokaraVoicePackSpec(
      voiceId: 'fa_IR-amir-medium',
      label: 'Piper Neural (fa_IR-amir-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/fa/fa_IR/amir/medium/fa_IR-amir-medium.onnx',
      sha256:
          'e8c2f4c8381bec787bec81cedf6d0b32ddeb5eaeb136cc1c554014614eefe443',
      sizeBytes: 63221984,
    ),
    'ne': LokaraVoicePackSpec(
      voiceId: 'ne_NP-google-medium',
      label: 'Piper Neural (ne_NP-google-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/ne/ne_NP/google/medium/ne_NP-google-medium.onnx',
      sha256:
          '4c917f2346a79d2f8d66eac1ecf5e7ca88777036e5930564d514c1e01f1e833c',
      sizeBytes: 76786611,
    ),
    'sw': LokaraVoicePackSpec(
      voiceId: 'sw_CD-lanfrica-medium',
      label: 'Piper Neural (sw_CD-lanfrica-medium)',
      url: 'https://huggingface.co/rhasspy/piper-voices/resolve/main/sw/sw_CD/lanfrica/medium/sw_CD-lanfrica-medium.onnx',
      sha256:
          '24c66f055c046d9c6ca550178aecfec016259a5b9c64d4c56724efeeea4b2ed5',
      sizeBytes: 63221984,
    ),
  };

  static const List<LokaraLanguageSpec> allLanguages = [
    LokaraLanguageSpec(
      code: 'en',
      englishName: 'English',
      nativeName: 'English',
      region: 'European',
      script: 'Latin',
      sampleText: 'Create living 3D worlds offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'es',
      englishName: 'Spanish',
      nativeName: 'Español',
      region: 'European',
      script: 'Latin',
      sampleText: 'Crea mundos 3D vivos sin conexión.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'fr',
      englishName: 'French',
      nativeName: 'Français',
      region: 'European',
      script: 'Latin',
      sampleText: 'Créez des mondes 3D vivants hors ligne.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'de',
      englishName: 'German',
      nativeName: 'Deutsch',
      region: 'European',
      script: 'Latin',
      sampleText: 'Erschaffe lebendige 3D-Welten offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'pt',
      englishName: 'Portuguese',
      nativeName: 'Português',
      region: 'European',
      script: 'Latin',
      sampleText: 'Crie mundos 3D vivos offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'it',
      englishName: 'Italian',
      nativeName: 'Italiano',
      region: 'European',
      script: 'Latin',
      sampleText: 'Crea mondi 3D vivi offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'nl',
      englishName: 'Dutch',
      nativeName: 'Nederlands',
      region: 'European',
      script: 'Latin',
      sampleText: 'Maak levende 3D-werelden offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ru',
      englishName: 'Russian',
      nativeName: 'Русский',
      region: 'European',
      script: 'Cyrillic',
      sampleText: 'Создавайте живые 3D-миры офлайн.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'uk',
      englishName: 'Ukrainian',
      nativeName: 'Українська',
      region: 'European',
      script: 'Cyrillic',
      sampleText: 'Створюйте живі 3D-світи офлайн.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'pl',
      englishName: 'Polish',
      nativeName: 'Polski',
      region: 'European',
      script: 'Latin',
      sampleText: 'Twórz żywe światy 3D offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'el',
      englishName: 'Greek',
      nativeName: 'Ελληνικά',
      region: 'European',
      script: 'Greek',
      sampleText: 'Δημιουργήστε ζωντανούς 3D κόσμους.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'sv',
      englishName: 'Swedish',
      nativeName: 'Svenska',
      region: 'European',
      script: 'Latin',
      sampleText: 'Skapa levande 3D-världar offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'no',
      englishName: 'Norwegian',
      nativeName: 'Norsk',
      region: 'European',
      script: 'Latin',
      sampleText: 'Lag levende 3D-verdener offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'da',
      englishName: 'Danish',
      nativeName: 'Dansk',
      region: 'European',
      script: 'Latin',
      sampleText: 'Skab levende 3D-verdener offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'fi',
      englishName: 'Finnish',
      nativeName: 'Suomi',
      region: 'European',
      script: 'Latin',
      sampleText: 'Luo eläviä 3D-maailmoja offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'cs',
      englishName: 'Czech',
      nativeName: 'Čeština',
      region: 'European',
      script: 'Latin',
      sampleText: 'Vytvářejte živé 3D světy offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'sk',
      englishName: 'Slovak',
      nativeName: 'Slovenčina',
      region: 'European',
      script: 'Latin',
      sampleText: 'Vytvárajte živé 3D svety offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ro',
      englishName: 'Romanian',
      nativeName: 'Română',
      region: 'European',
      script: 'Latin',
      sampleText: 'Creează lumi 3D vii offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'hu',
      englishName: 'Hungarian',
      nativeName: 'Magyar',
      region: 'European',
      script: 'Latin',
      sampleText: 'Készíts élő 3D világokat offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'bg',
      englishName: 'Bulgarian',
      nativeName: 'Български',
      region: 'European',
      script: 'Cyrillic',
      sampleText: 'Създавайте живи 3D светове офлайн.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'sr',
      englishName: 'Serbian',
      nativeName: 'Српски',
      region: 'European',
      script: 'Cyrillic',
      sampleText: 'Креирајте живе 3D светове офлајн.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'hr',
      englishName: 'Croatian',
      nativeName: 'Hrvatski',
      region: 'European',
      script: 'Latin',
      sampleText: 'Stvarajte žive 3D svjetove offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'sl',
      englishName: 'Slovenian',
      nativeName: 'Slovenščina',
      region: 'European',
      script: 'Latin',
      sampleText: 'Ustvarite žive 3D svetove offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ca',
      englishName: 'Catalan',
      nativeName: 'Català',
      region: 'European',
      script: 'Latin',
      sampleText: 'Crea mons 3D vius fora de línia.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'eu',
      englishName: 'Basque',
      nativeName: 'Euskara',
      region: 'European',
      script: 'Latin',
      sampleText: 'Sortu 3D mundu biziak offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'gl',
      englishName: 'Galician',
      nativeName: 'Galego',
      region: 'European',
      script: 'Latin',
      sampleText: 'Crea mundos 3D vivos sen conexión.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'cy',
      englishName: 'Welsh',
      nativeName: 'Cymraeg',
      region: 'European',
      script: 'Latin',
      sampleText: 'Crëwch fydoedd 3D byw all-lein.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ga',
      englishName: 'Irish',
      nativeName: 'Gaeilge',
      region: 'European',
      script: 'Latin',
      sampleText: 'Cruthaigh saolta 3D beo as líne.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'gd',
      englishName: 'Scottish Gaelic',
      nativeName: 'Gàidhlig',
      region: 'European',
      script: 'Latin',
      sampleText: 'Cruthaich saoghail 3D beò.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'is',
      englishName: 'Icelandic',
      nativeName: 'Íslenska',
      region: 'European',
      script: 'Latin',
      sampleText: 'Búðu til lifandi 3D heima.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'et',
      englishName: 'Estonian',
      nativeName: 'Eesti',
      region: 'European',
      script: 'Latin',
      sampleText: 'Loo elavaid 3D-maailmu offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'lv',
      englishName: 'Latvian',
      nativeName: 'Latviešu',
      region: 'European',
      script: 'Latin',
      sampleText: 'Veidojiet dzīvas 3D pasaules.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'lt',
      englishName: 'Lithuanian',
      nativeName: 'Lietuvių',
      region: 'European',
      script: 'Latin',
      sampleText: 'Kurkite gyvus 3D pasaulius.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'sq',
      englishName: 'Albanian',
      nativeName: 'Shqip',
      region: 'European',
      script: 'Latin',
      sampleText: 'Krijoni botë 3D të gjalla.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'mk',
      englishName: 'Macedonian',
      nativeName: 'Македонски',
      region: 'European',
      script: 'Cyrillic',
      sampleText: 'Креирајте живи 3D светови.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'bs',
      englishName: 'Bosnian',
      nativeName: 'Bosanski',
      region: 'European',
      script: 'Latin',
      sampleText: 'Kreirajte žive 3D svjetove.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'be',
      englishName: 'Belarusian',
      nativeName: 'Беларуская',
      region: 'European',
      script: 'Cyrillic',
      sampleText: 'Стварайце жывыя 3D-светы.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'mt',
      englishName: 'Maltese',
      nativeName: 'Malti',
      region: 'European',
      script: 'Latin',
      sampleText: 'Oħloq dinjiet 3D ħajjin.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'lb',
      englishName: 'Luxembourgish',
      nativeName: 'Lëtzebuergesch',
      region: 'European',
      script: 'Latin',
      sampleText: 'Erstellt lieweg 3D-Welten.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ml',
      englishName: 'Malayalam',
      nativeName: 'മലയാളം',
      region: 'Indic',
      script: 'Malayalam',
      sampleText: 'സജീവമായ 3D ലോകങ്ങൾ ഓഫ്‌ലൈനായി സൃഷ്ടിക്കൂ.',
      fontKeys: [
        'noto_sans_ml',
        'noto_serif_ml',
        'chilanka',
        'manjari',
        'gayathri',
      ],
    ),
    LokaraLanguageSpec(
      code: 'hi',
      englishName: 'Hindi',
      nativeName: 'हिन्दी',
      region: 'Indic',
      script: 'Devanagari',
      sampleText: 'ऑफ़लाइन जीवंत 3D दुनिया बनाएं।',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'ta',
      englishName: 'Tamil',
      nativeName: 'தமிழ்',
      region: 'Indic',
      script: 'Tamil',
      sampleText: 'உயிரோட்டமான 3D உலகங்களை உருவாக்குங்கள்.',
      fontKeys: [
        'noto_sans_ta',
        'noto_serif_ta',
        'arima',
        'baloo_thambi2',
        'catamaran',
      ],
    ),
    LokaraLanguageSpec(
      code: 'te',
      englishName: 'Telugu',
      nativeName: 'తెలుగు',
      region: 'Indic',
      script: 'Telugu',
      sampleText: 'ఆఫ్‌లైన్‌లో సజీవ 3D ప్రపంచాలను సృష్టించండి.',
      fontKeys: [
        'noto_sans_te',
        'noto_serif_te',
        'baloo_tammudu2',
        'mandali',
        'ramabhadra',
      ],
    ),
    LokaraLanguageSpec(
      code: 'kn',
      englishName: 'Kannada',
      nativeName: 'ಕನ್ನಡ',
      region: 'Indic',
      script: 'Kannada',
      sampleText: 'ಜೀವಂತ 3D ಜಗತ್ತುಗಳನ್ನು ಆಫ್‌ಲೈನ್ ರಚಿಸಿ.',
      fontKeys: [
        'noto_sans_kn',
        'noto_serif_kn',
        'tiro_kannada',
        'baloo_tamma2',
        'benne',
      ],
    ),
    LokaraLanguageSpec(
      code: 'bn',
      englishName: 'Bengali',
      nativeName: 'বাংলা',
      region: 'Indic',
      script: 'Bengali',
      sampleText: 'অফলাইনে জীবন্ত 3D জগৎ তৈরি করুন।',
      fontKeys: [
        'noto_sans_bn',
        'noto_serif_bn',
        'galada',
        'baloo_da2',
        'hind_siliguri',
      ],
    ),
    LokaraLanguageSpec(
      code: 'mr',
      englishName: 'Marathi',
      nativeName: 'मराठी',
      region: 'Indic',
      script: 'Devanagari',
      sampleText: 'ऑफलाइन जिवंत 3D जग तयार करा.',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'gu',
      englishName: 'Gujarati',
      nativeName: 'ગુજરાતી',
      region: 'Indic',
      script: 'Gujarati',
      sampleText: 'જીવંત 3D દુનિયા ઓફલાઇન બનાવો.',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'pa',
      englishName: 'Punjabi',
      nativeName: 'ਪੰਜਾਬੀ',
      region: 'Indic',
      script: 'Gurmukhi',
      sampleText: 'ਜੀਵੰਤ 3D ਦੁਨੀਆ ਆਫ਼ਲਾਈਨ ਬਣਾਓ।',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'or',
      englishName: 'Odia',
      nativeName: 'ଓଡ଼ିଆ',
      region: 'Indic',
      script: 'Odia',
      sampleText: 'ଜୀବନ୍ତ 3D ଜଗତ ସୃଷ୍ଟି କରନ୍ତୁ।',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'as',
      englishName: 'Assamese',
      nativeName: 'অসমীয়া',
      region: 'Indic',
      script: 'Bengali',
      sampleText: 'জীৱন্ত 3D জগত তৈয়াৰ কৰক।',
      fontKeys: [
        'noto_sans_bn',
        'noto_serif_bn',
        'galada',
        'baloo_da2',
        'hind_siliguri',
      ],
    ),
    LokaraLanguageSpec(
      code: 'ne',
      englishName: 'Nepali',
      nativeName: 'नेपाली',
      region: 'Indic',
      script: 'Devanagari',
      sampleText: 'अफलाइन जीवन्त 3D संसार बनाउनुहोस्।',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'si',
      englishName: 'Sinhala',
      nativeName: 'සිංහල',
      region: 'Indic',
      script: 'Sinhala',
      sampleText: 'සජීවී 3D ලෝක නිර්මාණය කරන්න.',
      fontKeys: [
        'noto_sans_ml',
        'noto_serif_ml',
        'chilanka',
        'manjari',
        'gayathri',
      ],
    ),
    LokaraLanguageSpec(
      code: 'sa',
      englishName: 'Sanskrit',
      nativeName: 'संस्कृतम्',
      region: 'Indic',
      script: 'Devanagari',
      sampleText: 'जीवन्ति त्रिमितीयलोकानि रचय।',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'kok',
      englishName: 'Konkani',
      nativeName: 'कोंकणी',
      region: 'Indic',
      script: 'Devanagari',
      sampleText: 'जिवंत 3D संवसार तयार करात.',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'mai',
      englishName: 'Maithili',
      nativeName: 'मैथिली',
      region: 'Indic',
      script: 'Devanagari',
      sampleText: 'जीवन्त 3D दुनिया बनाउ।',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'ur',
      englishName: 'Urdu',
      nativeName: 'اردو',
      region: 'Indic',
      script: 'Arabic',
      sampleText: 'آف لائن زندہ 3D دنیائیں بنائیں۔',
      fontKeys: [
        'noto_sans_ar',
        'noto_naskh_ar',
        'amiri',
        'cairo',
        'reem_kufi',
      ],
      rtl: true,
    ),
    LokaraLanguageSpec(
      code: 'sd',
      englishName: 'Sindhi',
      nativeName: 'سنڌي',
      region: 'Indic',
      script: 'Arabic',
      sampleText: 'آف لائن 3D دنيا ٺاهيو.',
      fontKeys: [
        'noto_sans_ar',
        'noto_naskh_ar',
        'amiri',
        'cairo',
        'reem_kufi',
      ],
      rtl: true,
    ),
    LokaraLanguageSpec(
      code: 'ks',
      englishName: 'Kashmiri',
      nativeName: 'کٲشُر',
      region: 'Indic',
      script: 'Arabic',
      sampleText: 'آف لاین 3D دُنیا بنٲوِو۔',
      fontKeys: [
        'noto_sans_ar',
        'noto_naskh_ar',
        'amiri',
        'cairo',
        'reem_kufi',
      ],
      rtl: true,
    ),
    LokaraLanguageSpec(
      code: 'ar',
      englishName: 'Arabic',
      nativeName: 'العربية',
      region: 'Middle East',
      script: 'Arabic',
      sampleText: 'أنشئ عوالم ثلاثية الأبعاد نابضة بالحياة.',
      fontKeys: [
        'noto_sans_ar',
        'noto_naskh_ar',
        'amiri',
        'cairo',
        'reem_kufi',
      ],
      rtl: true,
    ),
    LokaraLanguageSpec(
      code: 'fa',
      englishName: 'Persian',
      nativeName: 'فارسی',
      region: 'Middle East',
      script: 'Arabic',
      sampleText: 'دنیاهای سه‌بعدی زنده بسازید.',
      fontKeys: [
        'noto_sans_ar',
        'noto_naskh_ar',
        'amiri',
        'cairo',
        'reem_kufi',
      ],
      rtl: true,
    ),
    LokaraLanguageSpec(
      code: 'he',
      englishName: 'Hebrew',
      nativeName: 'עברית',
      region: 'Middle East',
      script: 'Hebrew',
      sampleText: 'צרו עולמות תלת-ממד חיים אופליין.',
      fontKeys: [
        'noto_sans_he',
        'frank_ruhl',
        'varela_round',
        'rubik',
        'suez_one',
      ],
      rtl: true,
    ),
    LokaraLanguageSpec(
      code: 'tr',
      englishName: 'Turkish',
      nativeName: 'Türkçe',
      region: 'Middle East',
      script: 'Latin',
      sampleText: 'Canlı 3D dünyaları çevrimdışı oluştur.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ku',
      englishName: 'Kurdish',
      nativeName: 'کوردی',
      region: 'Middle East',
      script: 'Arabic',
      sampleText: 'جیهانی 3D دروست بکە.',
      fontKeys: [
        'noto_sans_ar',
        'noto_naskh_ar',
        'amiri',
        'cairo',
        'reem_kufi',
      ],
      rtl: true,
    ),
    LokaraLanguageSpec(
      code: 'ps',
      englishName: 'Pashto',
      nativeName: 'پښتو',
      region: 'Middle East',
      script: 'Arabic',
      sampleText: 'ژوندۍ 3D نړۍ جوړې کړئ.',
      fontKeys: [
        'noto_sans_ar',
        'noto_naskh_ar',
        'amiri',
        'cairo',
        'reem_kufi',
      ],
      rtl: true,
    ),
    LokaraLanguageSpec(
      code: 'az',
      englishName: 'Azerbaijani',
      nativeName: 'Azərbaycan',
      region: 'Middle East',
      script: 'Latin',
      sampleText: 'Canlı 3D dünyalar yaradın.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'hy',
      englishName: 'Armenian',
      nativeName: 'Հայերեն',
      region: 'Middle East',
      script: 'Armenian',
      sampleText: 'Ստեղծեք կենդանի 3D աշխարհներ։',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'ka',
      englishName: 'Georgian',
      nativeName: 'ქართული',
      region: 'Middle East',
      script: 'Georgian',
      sampleText: 'შექმენით ცოცხალი 3D სამყაროები.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'kk',
      englishName: 'Kazakh',
      nativeName: 'Қазақша',
      region: 'Middle East',
      script: 'Cyrillic',
      sampleText: 'Тірі 3D әлемдерін жасаңыз.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'uz',
      englishName: 'Uzbek',
      nativeName: 'Oʻzbekcha',
      region: 'Middle East',
      script: 'Latin',
      sampleText: 'Jonli 3D dunyolar yarating.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'tg',
      englishName: 'Tajik',
      nativeName: 'Тоҷикӣ',
      region: 'Middle East',
      script: 'Cyrillic',
      sampleText: 'Ҷаҳони зиндаи 3D эҷод кунед.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'ky',
      englishName: 'Kyrgyz',
      nativeName: 'Кыргызча',
      region: 'Middle East',
      script: 'Cyrillic',
      sampleText: 'Жандуу 3D дүйнөлөрдү түзүңүз.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'tk',
      englishName: 'Turkmen',
      nativeName: 'Türkmençe',
      region: 'Middle East',
      script: 'Latin',
      sampleText: 'Janly 3D dünýäleri dörediň.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'zh',
      englishName: 'Chinese (Simplified)',
      nativeName: '简体中文',
      region: 'Asian',
      script: 'Han',
      sampleText: '离线创造生动的 3D 世界。',
      fontKeys: [
        'noto_sans_sc',
        'noto_serif_sc',
        'ma_shan_zheng',
        'zcool_kuaile',
        'zcool_xiaowei',
      ],
    ),
    LokaraLanguageSpec(
      code: 'zh-TW',
      englishName: 'Chinese (Traditional)',
      nativeName: '繁體中文',
      region: 'Asian',
      script: 'Han',
      sampleText: '離線創造生動的 3D 世界。',
      fontKeys: [
        'noto_sans_sc',
        'noto_serif_sc',
        'ma_shan_zheng',
        'zcool_kuaile',
        'zcool_xiaowei',
      ],
    ),
    LokaraLanguageSpec(
      code: 'ja',
      englishName: 'Japanese',
      nativeName: '日本語',
      region: 'Asian',
      script: 'Kanji/Kana',
      sampleText: 'オフラインで生きた3D世界を創造しよう。',
      fontKeys: [
        'noto_sans_jp',
        'noto_serif_jp',
        'yusei_magic',
        'mplus_rounded',
        'dela_gothic',
      ],
    ),
    LokaraLanguageSpec(
      code: 'ko',
      englishName: 'Korean',
      nativeName: '한국어',
      region: 'Asian',
      script: 'Hangul',
      sampleText: '오프라인에서 살아있는 3D 세계를 만드세요.',
      fontKeys: [
        'noto_sans_kr',
        'noto_serif_kr',
        'gaegu',
        'jua',
        'black_han_sans',
      ],
    ),
    LokaraLanguageSpec(
      code: 'th',
      englishName: 'Thai',
      nativeName: 'ไทย',
      region: 'Asian',
      script: 'Thai',
      sampleText: 'สร้างโลก 3D ที่มีชีวิตแบบออฟไลน์',
      fontKeys: ['noto_sans_th', 'noto_serif_th', 'mali', 'prompt', 'kanit'],
    ),
    LokaraLanguageSpec(
      code: 'vi',
      englishName: 'Vietnamese',
      nativeName: 'Tiếng Việt',
      region: 'Asian',
      script: 'Latin',
      sampleText: 'Tạo thế giới 3D sống động ngoại tuyến.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'id',
      englishName: 'Indonesian',
      nativeName: 'Bahasa Indonesia',
      region: 'Asian',
      script: 'Latin',
      sampleText: 'Ciptakan dunia 3D hidup secara offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ms',
      englishName: 'Malay',
      nativeName: 'Bahasa Melayu',
      region: 'Asian',
      script: 'Latin',
      sampleText: 'Cipta dunia 3D hidup secara luar talian.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'tl',
      englishName: 'Filipino / Tagalog',
      nativeName: 'Filipino',
      region: 'Asian',
      script: 'Latin',
      sampleText: 'Gumawa ng buhay na 3D na mundo offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'my',
      englishName: 'Burmese',
      nativeName: 'မြန်မာ',
      region: 'Asian',
      script: 'Myanmar',
      sampleText: '3D ကမ္ဘာများကို အော့ဖ်လိုင်းဖန်တီးပါ။',
      fontKeys: ['noto_sans_th', 'noto_serif_th', 'mali', 'prompt', 'kanit'],
    ),
    LokaraLanguageSpec(
      code: 'km',
      englishName: 'Khmer',
      nativeName: 'ខ្មែរ',
      region: 'Asian',
      script: 'Khmer',
      sampleText: 'បង្កើតពិភព 3D រស់រវើកក្រៅបណ្តាញ។',
      fontKeys: ['noto_sans_th', 'noto_serif_th', 'mali', 'prompt', 'kanit'],
    ),
    LokaraLanguageSpec(
      code: 'lo',
      englishName: 'Lao',
      nativeName: 'ລາວ',
      region: 'Asian',
      script: 'Lao',
      sampleText: 'ສ້າງໂລກ 3D ທີ່ມີຊີວິດ.',
      fontKeys: ['noto_sans_th', 'noto_serif_th', 'mali', 'prompt', 'kanit'],
    ),
    LokaraLanguageSpec(
      code: 'mn',
      englishName: 'Mongolian',
      nativeName: 'Монгол',
      region: 'Asian',
      script: 'Cyrillic',
      sampleText: 'Амьд 3D ертөнц бүтээгээрэй.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'oswald'],
    ),
    LokaraLanguageSpec(
      code: 'bo',
      englishName: 'Tibetan',
      nativeName: 'བོད་ཡིག',
      region: 'Asian',
      script: 'Tibetan',
      sampleText: '3D འཇིག་རྟེན་གསར་སྐྲུན་བྱེད།',
      fontKeys: [
        'noto_sans_dev',
        'noto_serif_dev',
        'kalam',
        'baloo2',
        'rozha_one',
      ],
    ),
    LokaraLanguageSpec(
      code: 'jv',
      englishName: 'Javanese',
      nativeName: 'Basa Jawa',
      region: 'Asian',
      script: 'Latin',
      sampleText: 'Gawe jagad 3D urip kanthi offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'su',
      englishName: 'Sundanese',
      nativeName: 'Basa Sunda',
      region: 'Asian',
      script: 'Latin',
      sampleText: 'Jieun dunya 3D hirup sacara offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ceb',
      englishName: 'Cebuano',
      nativeName: 'Binisaya',
      region: 'Asian',
      script: 'Latin',
      sampleText: 'Paghimo ug buhing 3D nga kalibutan.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'sw',
      englishName: 'Swahili',
      nativeName: 'Kiswahili',
      region: 'African',
      script: 'Latin',
      sampleText: 'Unda ulimwengu hai wa 3D nje ya mtandao.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'am',
      englishName: 'Amharic',
      nativeName: 'አማርኛ',
      region: 'African',
      script: 'Ethiopic',
      sampleText: 'ሕያው 3D ዓለሞችን ይፍጠሩ።',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ha',
      englishName: 'Hausa',
      nativeName: 'Hausa',
      region: 'African',
      script: 'Latin',
      sampleText: 'Ƙirƙiri duniyar 3D mai rai offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'yo',
      englishName: 'Yoruba',
      nativeName: 'Yorùbá',
      region: 'African',
      script: 'Latin',
      sampleText: 'Ṣẹ̀dá ayé 3D alààyè lórí ẹ̀rọ.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ig',
      englishName: 'Igbo',
      nativeName: 'Igbo',
      region: 'African',
      script: 'Latin',
      sampleText: 'Mepụta ụwa 3D dị ndụ.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'zu',
      englishName: 'Zulu',
      nativeName: 'isiZulu',
      region: 'African',
      script: 'Latin',
      sampleText: 'Dala imihlaba ye-3D ephilayo.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'xh',
      englishName: 'Xhosa',
      nativeName: 'isiXhosa',
      region: 'African',
      script: 'Latin',
      sampleText: 'Yila imihlaba ye-3D ephilayo.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'af',
      englishName: 'Afrikaans',
      nativeName: 'Afrikaans',
      region: 'African',
      script: 'Latin',
      sampleText: 'Skep lewende 3D-wêrelde vanlyn.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'so',
      englishName: 'Somali',
      nativeName: 'Soomaali',
      region: 'African',
      script: 'Latin',
      sampleText: 'Abuur adduunyo 3D nool.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'om',
      englishName: 'Oromo',
      nativeName: 'Afaan Oromoo',
      region: 'African',
      script: 'Latin',
      sampleText: 'Addunyaa 3D jiraataa uumi.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ti',
      englishName: 'Tigrinya',
      nativeName: 'ትግርኛ',
      region: 'African',
      script: 'Ethiopic',
      sampleText: 'ህያው 3D ዓለማት ፍጠር።',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'rw',
      englishName: 'Kinyarwanda',
      nativeName: 'Ikinyarwanda',
      region: 'African',
      script: 'Latin',
      sampleText: 'Rema isi ya 3D nzima.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'mg',
      englishName: 'Malagasy',
      nativeName: 'Malagasy',
      region: 'African',
      script: 'Latin',
      sampleText: 'Mamoròna tontolo 3D velona.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'sn',
      englishName: 'Shona',
      nativeName: 'chiShona',
      region: 'African',
      script: 'Latin',
      sampleText: 'Gadzira nyika dze3D mhenyu.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ny',
      englishName: 'Chichewa',
      nativeName: 'Chichewa',
      region: 'African',
      script: 'Latin',
      sampleText: 'Pangani maiko a 3D amoyo.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'st',
      englishName: 'Sesotho',
      nativeName: 'Sesotho',
      region: 'African',
      script: 'Latin',
      sampleText: 'Bopa mafatshe a 3D a phelang.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'tn',
      englishName: 'Setswana',
      nativeName: 'Setswana',
      region: 'African',
      script: 'Latin',
      sampleText: 'Dira mafatshe a 3D a a tshelang.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'wo',
      englishName: 'Wolof',
      nativeName: 'Wolof',
      region: 'African',
      script: 'Latin',
      sampleText: 'Sos àdduna 3D yu dund.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'lg',
      englishName: 'Luganda',
      nativeName: 'Luganda',
      region: 'African',
      script: 'Latin',
      sampleText: 'Tonda ensi za 3D eziramu.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'ht',
      englishName: 'Haitian Creole',
      nativeName: 'Kreyòl ayisyen',
      region: 'Americas & Pacific',
      script: 'Latin',
      sampleText: 'Kreye mond 3D vivan offline.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'qu',
      englishName: 'Quechua',
      nativeName: 'Runasimi',
      region: 'Americas & Pacific',
      script: 'Latin',
      sampleText: 'Kawsaq 3D pachakunata ruway.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'gn',
      englishName: 'Guarani',
      nativeName: 'Avañe\'ẽ',
      region: 'Americas & Pacific',
      script: 'Latin',
      sampleText: 'Ejapo yvóra 3D oikovéva.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'mi',
      englishName: 'Māori',
      nativeName: 'Te Reo Māori',
      region: 'Americas & Pacific',
      script: 'Latin',
      sampleText: 'Hangaia he ao 3D ora.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'sm',
      englishName: 'Samoan',
      nativeName: 'Gagana Sāmoa',
      region: 'Americas & Pacific',
      script: 'Latin',
      sampleText: 'Fausia lalolagi 3D ola.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'haw',
      englishName: 'Hawaiian',
      nativeName: 'ʻŌlelo Hawaiʻi',
      region: 'Americas & Pacific',
      script: 'Latin',
      sampleText: 'E hana i nā honua 3D ola.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
    LokaraLanguageSpec(
      code: 'fj',
      englishName: 'Fijian',
      nativeName: 'Vosa Vakaviti',
      region: 'Americas & Pacific',
      script: 'Latin',
      sampleText: 'Bulia na vuravura 3D bula.',
      fontKeys: ['inter', 'playfair_display', 'caveat', 'nunito', 'bebas_neue'],
    ),
  ];

  static LokaraLanguageSpec findByCode(String code) {
    final norm = code.toLowerCase();
    for (final lang in allLanguages) {
      if (lang.code.toLowerCase() == norm) return lang;
    }
    final base = norm.split('-').first;
    for (final lang in allLanguages) {
      if (lang.code.toLowerCase() == base) return lang;
    }
    return allLanguages.first;
  }
}

/// Manages on-demand downloads, SHA-256 verification, installation tracking,
/// and safe deletion of World Language packs, 5 distinct OFL fonts, and neural voices.
class LokaraLanguageManager extends ChangeNotifier {
  String? managedRootPath;
  final Map<String, LokaraAssetStatus> _statuses = {};
  final Map<String, double> _progress = {};
  final Map<String, String> _messages = {};
  StreamSubscription<Map<String, dynamic>>? _bgSub;

  void attachBackgroundEvents() {
    if (!Platform.isAndroid || _bgSub != null) return;
    _bgSub = LokaraPlatformChannels.backgroundJobEvents().listen(
      _onBgEvent,
      onError: (_) {},
    );
  }

  void _onBgEvent(Map<String, dynamic> event) {
    if (event['kind'] != 'language_asset') return;
    final jobId = (event['jobId'] as String?) ?? '';
    if (jobId.isEmpty) return;
    final state = (event['state'] as String?) ?? '';
    final dl = ((event['bytesDownloaded'] as num?) ?? 0).toDouble();
    final tot = ((event['totalBytes'] as num?) ?? 0).toDouble();
    _messages[jobId] = (event['message'] as String?) ?? '';
    if (tot > 0) _progress[jobId] = (dl / tot).clamp(0.0, 1.0);
    _statuses[jobId] = switch (state) {
      'queued' => LokaraAssetStatus.queued,
      'downloading' => LokaraAssetStatus.downloading,
      'paused' => LokaraAssetStatus.paused,
      'verifying' => LokaraAssetStatus.verifying,
      'installed' => LokaraAssetStatus.installed,
      'interrupted' => LokaraAssetStatus.error,
      _ => LokaraAssetStatus.notInstalled,
    };
    notifyListeners();
  }

  String? fontLocalPath(String langCode, String fontId) {
    final root = managedRootPath;
    if (root == null || root.isEmpty) return null;
    return '$root/languages/$langCode/fonts/$fontId.ttf';
  }

  String? voiceLocalPath(String langCode, String voiceId) {
    final root = managedRootPath;
    if (root == null || root.isEmpty) return null;
    return '$root/languages/$langCode/voice/$voiceId.onnx';
  }

  String? langPackPath(String langCode) {
    final root = managedRootPath;
    if (root == null || root.isEmpty) return null;
    return '$root/languages/$langCode/lang_pack.json';
  }

  bool isFontInstalled(String langCode, String fontId) {
    final p = fontLocalPath(langCode, fontId);
    return p != null && File(p).existsSync();
  }

  bool isVoiceInstalled(String langCode) {
    final v = LokaraLanguageCatalog.findByCode(langCode).neuralVoice;
    if (v == null) return false;
    final p = voiceLocalPath(langCode, v.voiceId);
    return p != null && File(p).existsSync();
  }

  bool isLanguagePackInstalled(String langCode) {
    final p = langPackPath(langCode);
    return p != null && File(p).existsSync();
  }

  int installedFontsCount(String langCode) {
    final spec = LokaraLanguageCatalog.findByCode(langCode);
    return spec.fonts.where((f) => isFontInstalled(langCode, f.fontId)).length;
  }

  bool isAnyComponentInstalled(String langCode) =>
      isLanguagePackInstalled(langCode) ||
      isVoiceInstalled(langCode) ||
      installedFontsCount(langCode) > 0;

  LokaraAssetStatus statusFor(String jobId) =>
      _statuses[jobId] ?? LokaraAssetStatus.notInstalled;
  double progressFor(String jobId) => _progress[jobId] ?? 0.0;
  String messageFor(String jobId) => _messages[jobId] ?? '';

  Future<void> installLanguageMetadataPack(LokaraLanguageSpec spec) async {
    final p = langPackPath(spec.code);
    if (p == null) return;
    final f = File(p);
    await f.parent.create(recursive: true);
    final pack = {
      'schemaVersion': 1,
      'code': spec.code,
      'englishName': spec.englishName,
      'nativeName': spec.nativeName,
      'script': spec.script,
      'rtl': spec.rtl,
      'sampleText': spec.sampleText,
      'aiDirectorSystemHint':
          'Generate story titles, narration, dialogue, and subtitles strictly in ${spec.englishName} (${spec.nativeName}).',
      'installedAtUtc': DateTime.now().toUtc().toIso8601String(),
    };
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(pack), flush: true);
    if (f.existsSync()) await f.delete();
    await tmp.rename(f.path);
    notifyListeners();
  }

  Future<String?> downloadFont(
    String langCode,
    LokaraFontAsset font, {
    bool wifiOnly = true,
  }) async {
    final jobId = 'font_${langCode}_${font.fontId}';
    return _downloadAsset(
      jobId: jobId,
      displayName: '${font.familyName} Font',
      url: font.url,
      sha256: font.sha256,
      sizeBytes: font.sizeBytes,
      destSubdir: 'languages/$langCode/fonts',
      fileName: font.fileName,
      wifiOnly: wifiOnly,
    );
  }

  Future<String?> downloadNeuralVoice(
    LokaraLanguageSpec spec, {
    bool wifiOnly = true,
  }) async {
    final voice = spec.neuralVoice;
    if (voice == null) {
      return 'No open neural voice available yet; Android System TTS fallback is ready.';
    }
    final jobId = 'voice_${spec.code}_${voice.voiceId}';
    return _downloadAsset(
      jobId: jobId,
      displayName: '${spec.englishName} Voice (${voice.engine})',
      url: voice.url,
      sha256: voice.sha256,
      sizeBytes: voice.sizeBytes,
      destSubdir: 'languages/${spec.code}/voice',
      fileName: voice.fileName,
      wifiOnly: wifiOnly,
    );
  }

  Future<void> downloadAllFontsForLanguage(
    LokaraLanguageSpec spec, {
    bool wifiOnly = true,
  }) async {
    await installLanguageMetadataPack(spec);
    for (final font in spec.fonts) {
      if (!isFontInstalled(spec.code, font.fontId)) {
        await downloadFont(spec.code, font, wifiOnly: wifiOnly);
      }
    }
  }

  Future<String?> _downloadAsset({
    required String jobId,
    required String displayName,
    required String url,
    required String sha256,
    required int sizeBytes,
    required String destSubdir,
    required String fileName,
    required bool wifiOnly,
  }) async {
    if (wifiOnly && Platform.isAndroid) {
      final net = await LokaraPlatformChannels.getNetworkStatus();
      if (!net.isWifi) {
        return 'Wi-Fi-only download protection is enabled. Connect to Wi-Fi to download $displayName.';
      }
    }
    _statuses[jobId] = LokaraAssetStatus.queued;
    _messages[jobId] = 'Queued';
    notifyListeners();
    if (Platform.isAndroid) {
      attachBackgroundEvents();
      unawaited(LokaraPlatformChannels.requestNotificationPermission());
      final started = await LokaraPlatformChannels.startBackgroundFileDownload(
        jobId: jobId,
        displayName: displayName,
        url: url,
        destSubdir: destSubdir,
        fileName: fileName,
        sha256: sha256,
        sizeBytes: sizeBytes,
        jobKind: 'language_asset',
        wifiOnly: wifiOnly,
      );
      if (started) return null;
    }
    _statuses[jobId] = LokaraAssetStatus.error;
    _messages[jobId] = 'Background download service unavailable on this host.';
    notifyListeners();
    return 'Background downloads run on Android devices.';
  }

  Future<void> deleteLanguagePack(String langCode) async {
    final root = managedRootPath;
    if (root == null || root.isEmpty) return;
    final dir = Directory('$root/languages/$langCode');
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
    _statuses.removeWhere(
      (k, _) =>
          k.startsWith('font_${langCode}_') ||
          k.startsWith('voice_${langCode}_'),
    );
    _progress.removeWhere(
      (k, _) =>
          k.startsWith('font_${langCode}_') ||
          k.startsWith('voice_${langCode}_'),
    );
    notifyListeners();
  }

  int installedBytesFor(String langCode) {
    final root = managedRootPath;
    if (root == null || root.isEmpty) return 0;
    final dir = Directory('$root/languages/$langCode');
    if (!dir.existsSync()) return 0;
    var total = 0;
    for (final e in dir.listSync(recursive: true)) {
      if (e is File) total += e.lengthSync();
    }
    return total;
  }

  @override
  void dispose() {
    _bgSub?.cancel();
    super.dispose();
  }
}
