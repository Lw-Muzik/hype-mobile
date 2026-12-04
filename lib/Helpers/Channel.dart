// ignore_for_file: constant_identifier_names
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class Channel {
  static MethodChannel channel = const MethodChannel("eq_app");

  static Future<T?> _invoke<T>(
    String method, [
    Map<String, dynamic>? args,
  ]) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      debugPrint('Channel error [$method]: ${e.message}');
      return null;
    } on MissingPluginException {
      debugPrint('Channel method not found: $method');
      return null;
    }
  }

  static Future<T> _invokeRequired<T>(
    String method,
    T fallback, [
    Map<String, dynamic>? args,
  ]) async {
    final result = await _invoke<T>(method, args);
    return result ?? fallback;
  }

  /// initializing Equalizer
  static void dispose() async {
    await _invoke("release");
  }

  static void showNativeMessage(String message) async {
    await _invoke("showNativeMessage", {"message": message});
  }

  static Future<List<Map<String, dynamic>>> getPreset() async {
    final result = await _invoke("getPresetNames");
    if (result == null) return [];
    List<String> p = (result as List).cast<String>();
    return List.generate(
      p.length,
      (index) => {"id": index, "preset": p[index]},
    );
  }

  static void setPreset(String p) async {
    await _invoke("setPreset", {"preset": p});
  }

  static void setBandLevel(int band, int level) async {
    await _invoke("setBandLevel", {"band": band, "level": level});
  }

  static Future<List<int>> getBandLevelRange() async {
    final result = await _invoke("getBandLevelRange");
    if (result == null) return [0, 0];
    return (result as List).cast<int>();
  }

  static Future<int> getBandLevel(int band) async {
    return await _invokeRequired<int>("getBandLevel", 0, {"_band": band});
  }

  static Future<bool> isEnabled() async {
    return await _invokeRequired<bool>("isEnabled", false);
  }

  static Future<String> getSetting() async {
    return await _invokeRequired<String>("getSettings", "");
  }

  static void setEqSettings({int nBands = 5}) async {
    await _invoke("setSettings", {"nBands": nBands});
  }

  static Future<List<int>> getBandFreq() async {
    final result = await _invoke("getBandFreq");
    if (result == null) return [];
    return (result as List).cast<int>();
  }

  static void enableEq(bool enabled) async {
    await _invoke("enableEq", {"enable": enabled});
  }

  static void enableBass(bool enable) async {
    await _invoke("enableBassBoost", {"enableBass": enable});
  }

  static Future<bool> isBassEnabled() async {
    return await _invokeRequired<bool>("isBassEnabled", false);
  }

  static Future<int> getBassStrength() async {
    return await _invokeRequired<int>("bassBoostStrength", 0);
  }

  static void setBassStrength(int strength) async {
    await _invoke("setBassBoostStrength", {"strength": strength});
  }

  // ==================== DVC (Direct Volume Control) ====================

  /// Enable DVC: saves the system volume and holds STREAM_MUSIC at max
  static Future<void> enableDvc() async {
    await _invoke("enableDvc", {});
  }

  /// Disable DVC: restores the saved system volume
  ///
  /// With [release] the route (not the listener) lets go: the system volume is
  /// not written and the saved original stays for the real disable.
  static Future<void> disableDvc({bool release = false}) async {
    await _invoke("disableDvc", {"release": release});
  }

  /// The active output's key (type + stable id when known), read from the
  /// device the music stream is routed to; null when unreadable.
  static Future<String?> probeDvcDeviceKey() =>
      _invoke<String>("getDvcDeviceKey");

  /// Applies a restore left pending by a disable on another output, once the
  /// output it was saved for is active again.
  static Future<void> applyPendingDvcRestore() async {
    await _invoke("applyPendingDvcRestore", {});
  }

  /// Check if DVC is currently active
  static Future<bool> isDvcActive() async {
    return await _invokeRequired<bool>("isDvcActive", false);
  }

  /// Get current system music volume
  static Future<int> getSystemVolume() async {
    return await _invokeRequired<int>("getSystemVolume", 0);
  }

  /// The real attenuation (dB) Android applies at music step [index] on the
  /// active output (API 28+); null where it cannot be read.
  static Future<double?> getMusicStreamDb(int index) async {
    final v = await _invoke<double>("getStreamVolumeDb", {"index": index});
    return v;
  }

  /// Get maximum system music volume
  static Future<int> getSystemMaxVolume() async {
    return await _invokeRequired<int>("getSystemMaxVolume", 15);
  }

  /// Volume panel: with [consume] on (and DVC off) Hype takes the volume keys
  /// while in the foreground and steps the music stream itself, in [levels]
  /// steps (0 = the system's own). Android only.
  ///
  /// With [fine] on, Hype takes the keys whatever [consume] says and forwards
  /// each press to Dart (the DVC volume-button event channel), which sets the
  /// music stream index with [setMusicStreamIndex] and trims the engine gain.
  static Future<void> setVolumeKeys({
    required bool consume,
    required int levels,
    bool systemWide = false,
    bool fine = false,
  }) async {
    await _invoke("setVolumeKeys", {
      "consume": consume,
      "levels": levels,
      "systemWide": systemWide,
      "fine": fine,
    });
  }

  /// Sets the music stream to [index] without showing the system volume UI.
  /// Android only.
  static Future<void> setMusicStreamIndex(int index) async {
    await _invoke("setMusicStreamIndex", {"index": index});
  }

  /// Whether an app on this phone answers the system audio effects panel
  /// (MusicFX). Android only.
  static Future<bool> hasMusicFx() async {
    return await _invokeRequired<bool>("hasMusicFx", false);
  }

  /// Opens the system audio effects panel for [sessionId]. False when nothing
  /// answered. Android only.
  static Future<bool> openMusicFx(int sessionId) async {
    return await _invoke<bool>("openMusicFx", {"sessionId": sessionId}) ??
        false;
  }

  /// EventChannel for hardware volume button events when DVC is active.
  /// Emits "up" or "down" strings.
  static const EventChannel _dvcVolumeButtonChannel = EventChannel(
    "eq_app/dvc_volume_button",
  );

  static Stream<String> get dvcVolumeButtonStream => _dvcVolumeButtonChannel
      .receiveBroadcastStream()
      .map((event) => event.toString());

  // ==================== Global EQ (System-Wide) ====================

  /// Emits `false` when the global EQ service is stopped from its own
  /// notification (Dart did not ask for it). Android only.
  static const EventChannel _globalEqStoppedChannel = EventChannel(
    "eq_app/global_eq_stopped",
  );

  static Stream<bool> get globalEqStoppedStream =>
      _globalEqStoppedChannel.receiveBroadcastStream().map((e) => e == true);

  /// Enable or disable global EQ (applies EQ to all apps). [preset] is the
  /// name shown in its notification.
  /// Returns true if the command was accepted, false if API < 28.
  static Future<bool> enableGlobalEq(bool enable, {String? preset}) async {
    return await _invokeRequired<bool>("enableGlobalEq", false, {
      "enable": enable,
      "preset": preset,
    });
  }

  /// Update the preset name shown in the global EQ notification.
  static Future<bool> updateGlobalEqPreset(String preset) async {
    return await _invokeRequired<bool>("updateGlobalEqPreset", false, {
      "preset": preset,
    });
  }

  /// Check if global EQ is currently running.
  static Future<bool> isGlobalEqEnabled() async {
    return await _invokeRequired<bool>("isGlobalEqEnabled", false);
  }

  /// As [isGlobalEqEnabled], but null when the question could not be asked
  /// (a channel error): "unknown" must not be read as "stopped".
  static Future<bool?> isGlobalEqRunning() => _invoke<bool>("isGlobalEqEnabled");

  /// Whether the service was last stopped from its notification by a person
  /// (null when unknown).
  static Future<bool?> globalEqStoppedByUser() =>
      _invoke<bool>("globalEqStoppedByUser");

  /// Check if global EQ is available on this device (API 28+).
  static Future<bool> isGlobalEqAvailable() async {
    return await _invokeRequired<bool>("isGlobalEqAvailable", false);
  }

  /// Returns list of {package, name} maps for apps currently playing audio.
  static Future<List<Map<String, String>>> getPlayingApps() async {
    final result = await _invoke<List<dynamic>>("getPlayingApps");
    if (result == null) return [];
    return result.map((e) => Map<String, String>.from(e as Map)).toList();
  }

  /// Returns the PNG icon bytes for a given package name, or null if unavailable.
  static Future<Uint8List?> getAppIcon(String packageName) async {
    return await _invoke<Uint8List>("getAppIcon", {"package": packageName});
  }

  /// Check if battery optimization is disabled (app is unrestricted).
  static Future<bool> isBatteryOptimizationDisabled() async {
    return await _invokeRequired<bool>("isBatteryOptimizationDisabled", false);
  }

  /// Request the user to disable battery optimization for this app.
  static Future<bool> requestDisableBatteryOptimization() async {
    return await _invokeRequired<bool>(
      "requestDisableBatteryOptimization",
      false,
    );
  }

  // ==================== Custom DSP Room Effects ====================

  /// Enable/disable FDN reverb
  static Future<void> dspSetReverbEnabled(bool enabled) async {
    await _invoke("dspSetReverbEnabled", {"enabled": enabled});
  }

  /// Room size (0.0 - 1.0) — scales delay line lengths
  static Future<void> dspSetRoomSize(double value) async {
    await _invoke("dspSetRoomSize", {"value": value});
  }

  /// Decay (0.0 - 1.0) — maps to RT60 (0.1s - 15s)
  static Future<void> dspSetDecay(double value) async {
    await _invoke("dspSetDecay", {"value": value});
  }

  /// Damping (0.0 - 1.0) — feedback lowpass (0=bright, 1=dark)
  static Future<void> dspSetDamping(double value) async {
    await _invoke("dspSetDamping", {"value": value});
  }

  /// Pre-delay in ms (0 - 200)
  static Future<void> dspSetPreDelay(double ms) async {
    await _invoke("dspSetPreDelay", {"value": ms});
  }

  /// Diffusion (0.0 - 1.0) — echo density
  static Future<void> dspSetDiffusion(double value) async {
    await _invoke("dspSetDiffusion", {"value": value});
  }

  /// Reverb wet/dry mix (0.0 - 1.0)
  static Future<void> dspSetReverbWetDry(double value) async {
    await _invoke("dspSetReverbWetDry", {"value": value});
  }

  /// Stereo Expand amount, 0..1 (0 = off, 1 = sides +9.5 dB).
  static Future<void> dspSetStereoExpand(double value) async {
    await _invoke("dspSetStereoExpand", {"value": value});
  }

  /// Headroom trim in dB, -10..0 (summed into the input gain).
  static Future<void> dspSetHeadroomDb(double dB) async {
    await _invoke("dspSetHeadroomDb", {"value": dB});
  }

  /// Smooth equalizer/tone gains on or off: the engine plays the graphic EQ
  /// and tone boosts scaled by the playback level (see smooth_gains.h).
  static Future<void> dspSetSmoothGains(bool enabled) async {
    await _invoke("dspSetSmoothGains", {"enabled": enabled});
  }

  /// Preamp in dB (-24..+24) of the active speaker/headphone correction
  /// profile; the engine applies it only while the speaker EQ is on.
  static Future<void> dspSetSpeakerPreampDb(double dB) async {
    await _invoke("dspSetSpeakerPreampDb", {"value": dB});
  }

  /// Track gain in dB (-30..+24) for ONE player's engine, addressed by
  /// [AudioPlayer.playerId]. Native caches it per id.
  static Future<void> dspSetTrackGainDb(String playerId, double dB) async {
    await _invoke("dspSetTrackGainDb", {"playerId": playerId, "value": dB});
  }

  /// iOS only: the raw Replay Gain tag strings of a Music-library item
  /// (`ipod-library://…`), keyed `trackGain`, `trackPeak`, `albumGain`,
  /// `albumPeak`; null when it has none, is protected, cannot be read, or on
  /// a platform without the method.
  static Future<Map<String, String>?> rgReadTags(String uri) async {
    final raw = await _invoke<Map<Object?, Object?>>("rgReadTags", {
      "uri": uri,
    });
    if (raw == null) return null;
    final out = <String, String>{};
    raw.forEach((k, v) {
      if (k is String && v is String) out[k] = v;
    });
    return out.isEmpty ? null : out;
  }

  /// The track gain in dB the player's NEXT queue item takes at the sample
  /// boundary where it starts playing (gapless queues, where one player plays
  /// every item). [uri] is the item's URL exactly as the platform player sees
  /// it: iOS matches its tap by it, Android ignores it. Latest value wins.
  static Future<void> dspSetNextTrackGainDb(
    String playerId,
    String uri,
    double dB,
  ) async {
    await _invoke("dspSetNextTrackGainDb", {
      "playerId": playerId,
      "uri": uri,
      "dB": dB,
    });
  }

  /// Master volume in dB, -30..0 (-30 is silence); applied to every engine.
  static Future<void> dspSetMasterVolumeDb(double dB) async {
    await _invoke("dspSetMasterVolumeDb", {"value": dB});
  }

  /// Mono downmix on/off.
  static Future<void> dspSetMono(bool enabled) async {
    await _invoke("dspSetMono", {"enabled": enabled});
  }

  /// Stereo balance, -1 (left) .. 1 (right).
  static Future<void> dspSetBalance(double value) async {
    await _invoke("dspSetBalance", {"value": value});
  }

  /// Enable/disable BS2B crossfeed
  static Future<void> dspSetCrossfeedEnabled(bool enabled) async {
    await _invoke("dspSetCrossfeedEnabled", {"enabled": enabled});
  }

  /// Set crossfeed filter params (cutoffHz: 100-2000, feedLevelDb: 1-15)
  static Future<void> dspSetCrossfeedParams(
    double cutoffHz,
    double feedLevelDb,
  ) async {
    await _invoke("dspSetCrossfeedParams", {
      "cutoff": cutoffHz,
      "feed": feedLevelDb,
    });
  }

  // ==================== 3D Surround ====================
  //
  // A port of the desktop stage (crates/hm-dsp/src/surround3d.rs). Both
  // platforms answer these three names with the same C++ underneath, so
  // nothing here needs to know which one it is talking to.

  /// Turn the virtual speaker ring on or off.
  static Future<void> dspSetSurround3dEnabled(bool enabled) async {
    await _invoke("dspSetSurround3dEnabled", {"enabled": enabled});
  }

  /// [intensity] is the dry/wet mix (0–1); [subwoofer] the LFE level (0–1).
  static Future<void> dspSetSurround3dParams(
    double intensity,
    double subwoofer,
  ) async {
    await _invoke("dspSetSurround3dParams", {
      "intensity": intensity,
      "subwoofer": subwoofer,
    });
  }

  /// Which speakers in the ring are switched on.
  ///
  /// Switching a side ("tweeter") off folds its highs back into the front
  /// speaker rather than dropping them, so the result is a different image, not
  /// a duller one.
  static Future<void> dspSetSurround3dSpeakers({
    required bool frontL,
    required bool frontR,
    required bool sideL,
    required bool sideR,
    required bool surroundL,
    required bool surroundR,
  }) async {
    await _invoke("dspSetSurround3dSpeakers", {
      "frontL": frontL,
      "frontR": frontR,
      "sideL": sideL,
      "sideR": sideR,
      "surroundL": surroundL,
      "surroundR": surroundR,
    });
  }

  // ==================== Tone Controls (Bass/Treble) ====================

  /// Enable/disable tone controls (independent bass/treble shelf filters)
  static Future<void> dspSetToneEnabled(bool enabled) async {
    await _invoke("dspSetToneEnabled", {"enabled": enabled});
  }

  /// Bass gain (-15 to +15 dB)
  static Future<void> dspSetBassGain(double dB) async {
    await _invoke("dspSetBassGain", {"value": dB});
  }

  /// Bass frequency (20 - 500 Hz, default 80)
  static Future<void> dspSetBassFreq(double hz) async {
    await _invoke("dspSetBassFreq", {"value": hz});
  }

  /// Bass Q (0.1 - 4.0, default 0.707)
  static Future<void> dspSetBassQ(double q) async {
    await _invoke("dspSetBassQ", {"value": q});
  }

  /// Treble gain (-15 to +15 dB)
  static Future<void> dspSetTrebleGain(double dB) async {
    await _invoke("dspSetTrebleGain", {"value": dB});
  }

  /// Treble frequency (1000 - 20000 Hz, default 10000)
  static Future<void> dspSetTrebleFreq(double hz) async {
    await _invoke("dspSetTrebleFreq", {"value": hz});
  }

  /// Treble Q (0.1 - 4.0, default 0.707)
  static Future<void> dspSetTrebleQ(double q) async {
    await _invoke("dspSetTrebleQ", {"value": q});
  }

  // ==================== Output Limiter ====================

  /// Enable/disable output limiter (on by default — safety net)
  static Future<void> dspSetLimiterEnabled(bool enabled) async {
    await _invoke("dspSetLimiterEnabled", {"enabled": enabled});
  }

  // ==================== Speaker Correction EQ (AutoEq) ====================

  static Future<void> setSpeakerEqEnabled(bool enabled) async {
    await _invoke("setSpeakerEqEnabled", {"enabled": enabled});
  }

  static Future<void> setSpeakerEqBands(
    List<Map<String, dynamic>> bands,
  ) async {
    final freqs = bands.map((b) => (b['fc'] as num).toDouble()).toList();
    final gains = bands.map((b) => (b['gain'] as num).toDouble()).toList();
    final qs = bands.map((b) => (b['q'] as num).toDouble()).toList();
    final types = bands.map((b) => (b['type'] as int)).toList();
    await _invoke("setSpeakerEqBands", {
      "freqs": freqs,
      "gains": gains,
      "qs": qs,
      "types": types,
    });
  }

  static Future<void> clearSpeakerEq() async {
    await _invoke("clearSpeakerEq");
  }

  // ----------- MBC Compressor (C++ pipeline) ------------------

  static void setDspNoiseThreshold(double noiseValue) async {
    await _invoke("setDspNoiseThreshold", {"noiseThreshold": noiseValue});
  }

  static void setDspKneeWidth(double kneeWidth) async {
    await _invoke("kneeWidth", {"kneeWidth": kneeWidth});
  }

  static void setPreGain(double preGain) async {
    await _invoke("setPreGain", {"preGain": preGain});
  }

  static void setDspExpandRatio(double expandRatio) async {
    await _invoke("expandRatio", {"expandRatio": expandRatio});
  }

  /// Deletes a FOLDER and everything in it. Returns whether it worked.
  ///
  /// Used to be `void` over a native handler that never answered, so the future
  /// never completed and no caller could tell success from failure.
  static Future<bool> deleteManager(String path) async {
    final ok = await _invoke<bool>("deleteManager", {"filePath": path});
    return ok ?? false;
  }

  /// Deletes ONE track from the device. Returns whether the file is now gone.
  ///
  /// On Android 11+ a track the app did not write needs the user's consent, so
  /// this can show a system dialog and only completes once they answer — false
  /// means they declined or it failed, and the caller must not remove the track
  /// from the library on that answer.
  static Future<bool> deleteAudio(String path) async {
    final ok = await _invoke<bool>("deleteAudio", {"filePath": path});
    return ok ?? false;
  }

  // ==================== 32-Band Graphic EQ (Pre-EQ) ====================

  static Future<void> setGraphicBandGain(int band, double gain) async {
    await _invoke("setGraphicBandGain", {"band": band, "gain": gain});
  }

  static Future<double> getGraphicBandGain(int band) async {
    return await _invokeRequired<double>("getGraphicBandGain", 0.0, {
      "band": band,
    });
  }

  static Future<void> setGraphicAllBands(List<double> gains) async {
    await _invoke("setGraphicAllBands", {"gains": gains});
  }

  /// Sets the graphic EQ layout and all band gains in one native call, so no
  /// audio block plays old gains at new centres. [centresHz] are the band
  /// centres, [cutoffsHz] the system-wide effect's band edges (Android only;
  /// iOS ignores them), [gainsDb] the nominal gain of each band. All three
  /// lists have one entry per band.
  static Future<void> setGraphicLayout(
    List<double> centresHz,
    List<double> cutoffsHz,
    List<double> gainsDb,
  ) async {
    await _invoke("setGraphicLayout", {
      "freqs": centresHz,
      "cutoffs": cutoffsHz,
      "gains": gainsDb,
    });
  }

  static Future<List<double>> getGraphicAllBands() async {
    final result = await _invoke("getGraphicAllBands");
    if (result == null) return List.filled(32, 0.0);
    return (result as List).map((e) => (e as num).toDouble()).toList();
  }

  // ==================== 32-Band Parametric EQ (Post-EQ) ====================

  static Future<void> setParametricBand(
    int band,
    double freq,
    double gain, {
    double q = 1.4,
    int filterType = 0,
    bool enabled = true,
  }) async {
    await _invoke("setParametricBand", {
      "band": band,
      "freq": freq,
      "gain": gain,
      "q": q,
      "filterType": filterType,
      "enabled": enabled,
    });
  }

  static Future<void> setParametricAllBands(
    List<double> freqs,
    List<double> gains, {
    List<double>? qs,
  }) async {
    await _invoke("setParametricAllBands", {
      "freqs": freqs,
      "gains": gains,
      if (qs != null) "qs": qs,
    });
  }

  // ==================== Preamp ====================

  static Future<void> setPreamp(double gain) async {
    await _invoke("setPreamp", {"gain": gain});
  }

  static Future<double> getPreamp() async {
    return await _invokeRequired<double>("getPreamp", 0.0);
  }

  // ==================== MBC Toggle ====================

  static Future<void> enableMbc(bool enable) async {
    await _invoke("enableMbc", {"enable": enable});
  }

  static Future<bool> isMbcEnabled() async {
    return await _invokeRequired<bool>("isMbcEnabled", false);
  }

  // ==================== Device Detection ====================

  static Future<bool> isDynamicsProcessingAvailable() async {
    return await _invokeRequired<bool>("isDynamicsProcessingAvailable", false);
  }

  static Future<String> getAudioOutputType() async {
    return await _invokeRequired<String>("getAudioOutputType", "speaker");
  }

  /// The output type, or null when it could not be read (no platform side, as
  /// in a headless start). Unlike [getAudioOutputType] it has no fallback.
  static Future<String?> probeAudioOutputType() =>
      _invoke<String>("getAudioOutputType");

  /// Android's "Disable absolute volume" developer option: true when on, false
  /// when off, null when unknown (unreadable, or no platform side).
  static Future<bool?> isBtAbsoluteVolumeDisabled() async {
    return await _invoke<bool>("isBtAbsoluteVolumeDisabled");
  }

  /// What the player's engine reports right now, for the Audio Info page:
  /// `{sampleRate, channels, codec, bitrate, limiterReductionDb}` — any key
  /// may be missing; null when there is no platform side or no engine yet.
  static Future<Map<String, dynamic>?> getAudioInfo(String playerId) async {
    final raw = await _invoke<Map<dynamic, dynamic>>(
      "getAudioInfo",
      {"playerId": playerId},
    );
    return raw?.map((k, v) => MapEntry(k.toString(), v));
  }

  static void setSessionId(int sessionId) async {
    await _invoke("init", {"sessionId": sessionId});
  }

  // ==================== Audio Fingerprinting ====================

  /// Generates a Chromaprint fingerprint from an audio file.
  /// Returns {fingerprint: String, duration: int (seconds)} or null on failure.
  static Future<Map<String, dynamic>?> generateFingerprint(
    String filePath,
  ) async {
    final result = await _invoke<Map>("generateFingerprint", {
      "filePath": filePath,
    });
    if (result == null) return null;
    return Map<String, dynamic>.from(result);
  }

  /// Writes metadata tags to an audio file (fill-empty policy).
  /// Supports MP3, M4A, FLAC, OGG, WMA via JAudioTagger.
  /// [artworkPath] optional local path to cover art image to embed.
  static Future<bool> writeTags(
    String filePath,
    Map<String, String> tags, {
    String? artworkPath,
  }) async {
    return await _invokeRequired<bool>("writeTags", false, {
      "filePath": filePath,
      "tags": tags,
      if (artworkPath != null) "artworkPath": artworkPath,
    });
  }

  /// Opens the system share sheet with [text] (a song's link).
  static Future<bool> shareText(String text) =>
      _invokeRequired<bool>("shareText", false, {"text": text});

  /// Opens the system share sheet with the audio file at [filePath]. False
  /// when it can't be shared — on Android, a file the media library doesn't
  /// list.
  static Future<bool> shareAudio(String filePath) =>
      _invokeRequired<bool>("shareAudio", false, {"filePath": filePath});

  /// Opens the system share sheet with a PNG the app drew. On Android it must
  /// be inside the cache's `recap` folder, the only one shared.
  static Future<bool> shareImage(String filePath) =>
      _invokeRequired<bool>("shareImage", false, {"filePath": filePath});

  /// Triggers Android MediaStore re-scan for the given file path.
  /// Call after writing tags so queries return updated metadata.
  static Future<void> scanMediaFile(String filePath) async {
    await _invoke("scanMediaFile", {"filePath": filePath});
  }

  // ==================== YouTube downloads ====================

  /// Why the last [finishYtDownload] failed (native text), null after a success.
  static String? lastFinishError;

  /// Writes [src] (YouTube's untagged streaming MP4) to [dst] as a plain,
  /// tagged .m4a — the audio copied as is. [tags] is
  /// `YtSongTags.toChannel()`. False when it couldn't; [dst] is then absent
  /// and [lastFinishError] holds the native reason.
  static Future<bool> finishYtDownload(
    String src,
    String dst,
    Map<String, Object?> tags,
  ) async {
    // Native answers true, or the failure text.
    final answer = await _invoke<Object>("finishYtDownload", {
      "src": src,
      "dst": dst,
      "tags": tags,
    });
    if (answer == true) {
      lastFinishError = null;
      return true;
    }
    lastFinishError = answer is String ? answer : 'no answer from native';
    return false;
  }

  /// Writes each `replacement` file over its `path` — another app's files
  /// after one consent dialog for the batch (Android) — and re-scans them.
  /// Answers path → whether it was replaced.
  static Future<Map<String, bool>> replaceAudioFiles(
    List<({String path, String replacement})> files,
  ) async {
    final answer = await _invoke<Object>("replaceAudioFiles", {
      "files": [
        for (final f in files) {"path": f.path, "replacement": f.replacement},
      ],
    });
    if (answer is! Map) return const {};
    return {
      for (final e in answer.entries)
        if (e.key is String) e.key as String: e.value == true,
    };
  }

  // ==================== Audio Metadata Extraction ====================

  /// Extracts metadata from any audio format via MediaMetadataRetriever.
  /// Works with HTTP URLs (for cloud files) using auth headers.
  /// Returns: {title, artist, album, durationMs, hasArtwork}
  static Future<Map<String, dynamic>?> extractAudioMetadata({
    required String url,
    Map<String, String> headers = const {},
    String? artworkPath,
  }) async {
    final result = await _invoke<Map>("extractAudioMetadata", {
      "url": url,
      "headers": headers,
      "artworkPath": artworkPath,
    });
    if (result == null) return null;
    return Map<String, dynamic>.from(result);
  }

  // ==================== Live Stems ====================
  //
  // Vocals / drums / instruments while a song plays. The native engine
  // separates ahead of the playhead and follows the player by itself, so Dart
  // never says which song is playing — it only supplies the model, the levels,
  // and whether the engine should be working at all. Same names and shapes on
  // Android and iOS.

  // The answers below are read as `Object` and checked, rather than cast by
  // `invokeMethod<T>`: a native side that answers with the wrong type must
  // read as "no", not throw a TypeError into the UI.

  /// Loads `vocals.onnx`, `drums.onnx`, `bass.onnx` and `other.onnx` from
  /// [dir]. False when the files can't be loaded — or the engine isn't there.
  static Future<bool> stemsLoadModel(String dir) async {
    return await _invoke<Object>("stemsLoadModel", {"dir": dir}) == true;
  }

  static Future<void> stemsUnloadModel() async {
    await _invoke("stemsUnloadModel");
  }

  /// Times a short separation on the loaded model:
  /// `{ok: bool, rtf: double, millis: int, error: String?}`, or null when the
  /// engine didn't answer.
  static Future<Map<String, dynamic>?> stemsBenchmark() async {
    final result = await _invoke<Object>("stemsBenchmark");
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  /// Armed = the Stems tab is on screen, or the mix differs from the
  /// original. Disarmed, the engine stops separating and plays the original.
  static Future<void> stemsSetArmed(bool armed) async {
    await _invoke("stemsSetArmed", {"armed": armed});
  }

  /// Effective gains, 0–1 (a muted stem is 0). 1/1/1 is the original.
  static Future<void> stemsSetLevels({
    required double vocals,
    required double drums,
    required double instruments,
  }) async {
    await _invoke("stemsSetLevels", {
      "vocals": vocals,
      "drums": drums,
      "instruments": instruments,
    });
  }

  /// A local copy of the stream the player is playing from [url] (the exact
  /// URI string it was given): the engine separates the copy instead of
  /// reporting the track as a stream it can't read ahead of the playhead.
  static Future<void> stemsProvideStream(String url, String path) async {
    await _invoke("stemsProvideStream", {"url": url, "path": path});
  }

  /// The engine's current state, shaped like a [stemsEvents] event.
  static Future<Map<String, dynamic>?> stemsGetStatus() async {
    final result = await _invoke<Object>("stemsGetStatus");
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  static const EventChannel _stemsEventChannel = EventChannel(
    "eq_app/stems_events",
  );

  /// `{state: idle|preparing|ready|unavailable|error, reason: String?,
  /// progress: 0–1, aheadSeconds: double, trackKey: String?}`.
  static Stream<Map<String, dynamic>> get stemsEvents => _stemsEventChannel
      .receiveBroadcastStream()
      .where((event) => event is Map)
      .map((event) => Map<String, dynamic>.from(event as Map));

  // ==================== Lyrics ====================

  /// Reads embedded lyrics from any audio format (MP3, M4A, FLAC, OGG, WMA).
  static Future<String?> readLyrics(String filePath) async {
    return await _invoke<String>("readLyrics", {"filePath": filePath});
  }

  /// Writes lyrics text into the ID3v2 USLT frame of an MP3 file.
  static Future<bool> writeLyrics(String filePath, String lyrics) async {
    return await _invokeRequired<bool>("writeLyrics", false, {
      "filePath": filePath,
      "lyrics": lyrics,
    });
  }

  // ==================== Headset / Bluetooth media keys (Android) ====================

  static const EventChannel _mediaButtonChannel = EventChannel(
    'eq_app/media_buttons',
  );
  static const MethodChannel _mediaButtonControl = MethodChannel(
    'eq_app/media_buttons_ctl',
  );

  /// How long to wait before asking again for a media-button handler that is
  /// not registered yet.
  @visibleForTesting
  static Duration mediaButtonRetryDelay = const Duration(seconds: 1);

  /// Raw media-key events (`keyCode`, `down`, `repeat`, `deviceId`,
  /// `deviceName`, `btOutput`, or `longPress`) from the platform, preceded by
  /// one `{connected: true}` marker once the handler is found.
  ///
  /// The native handlers are registered on the engine before Dart runs, but
  /// not on every engine at once (the one Hype Connect starts without an
  /// activity gets them from its own attach), so a handler that is not there
  /// yet is asked for again rather than failing: nothing is thrown, and no
  /// events come until it exists.
  static Stream<Map<Object?, Object?>> get mediaButtonEvents async* {
    for (var attempt = 0; attempt < 30; attempt++) {
      try {
        await _mediaButtonControl.invokeMethod<bool>('attached');
      } on MissingPluginException {
        await Future<void>.delayed(mediaButtonRetryDelay);
        continue;
      } on PlatformException catch (e) {
        debugPrint('Media buttons unavailable: ${e.message}');
        return;
      }
      // Tells the listener the handler exists now, so it can send what it
      // could not while the handler was missing.
      yield const {'connected': true};
      yield* _mediaButtonChannel
          .receiveBroadcastStream()
          .where((event) => event is Map)
          .map((event) => Map<Object?, Object?>.from(event as Map));
      return;
    }
  }

  /// Tells the platform whether to answer headset keys, whether Hype is
  /// playing, and whether it should take over the system's long-press voice
  /// search ([longPressProxy]), and for which output: a hold on a source that
  /// does not want it goes on to voice search.
  static Future<void> setButtonPolicy({
    required bool respond,
    required bool playing,
    required bool longPressProxy,
    required bool wiredLongPress,
    required bool bluetoothLongPress,
  }) async {
    try {
      await _mediaButtonControl.invokeMethod<void>('setButtonPolicy', {
        'respond': respond,
        'playing': playing,
        'longPressProxy': longPressProxy,
        'wiredLongPress': wiredLongPress,
        'bluetoothLongPress': bluetoothLongPress,
      });
    } on MissingPluginException {
      debugPrint('Media button policy: no handler yet');
    } on PlatformException catch (e) {
      debugPrint('Media button policy failed: ${e.message}');
    }
  }

  /// Beeps and/or a short buzz for a recognised headset command.
  static Future<void> buttonFeedback({
    required int beeps,
    required int toneVolume,
    required bool vibrate,
  }) async {
    try {
      await _mediaButtonControl.invokeMethod<void>('buttonFeedback', {
        'beeps': beeps,
        'toneVolume': toneVolume,
        'vibrate': vibrate,
      });
    } on MissingPluginException {
      debugPrint('Button feedback: no handler yet');
    } on PlatformException catch (e) {
      debugPrint('Button feedback failed: ${e.message}');
    }
  }
}
