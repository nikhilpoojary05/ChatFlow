/// Configuration for Cloudinary, which hosts chat media (photos, video and
/// voice notes) and profile pictures.
///
/// Firebase Storage would have been the natural fit — the participant-scoped
/// rules for it are still in `storage.rules` — but enabling it on a recently
/// created project requires the Blaze plan. Cloudinary's free tier covers this
/// app's needs without a card.
///
/// ## Setting this up
///
/// 1. Create a free account at https://cloudinary.com
/// 2. The dashboard shows your **Cloud name** — put it in [cloudName].
/// 3. Settings → Upload → Upload presets → *Add upload preset*
///    - Signing Mode: **Unsigned**
///    - Give it a name and put that in [uploadPreset]
/// 4. On that same preset, set the restrictions that stand in for security:
///    - Max file size: 50 MB
///    - Allowed formats: jpg, jpeg, png, gif, webp, mp4, mov, m4a, aac
///
/// ## What "unsigned" means here
///
/// Unsigned uploads let the app upload without holding an API secret, which is
/// the only way to upload directly from a client with no backend. The cost is
/// that anyone who extracts [cloudName] and [uploadPreset] from the app can
/// upload to your account too — hence the size and format restrictions above,
/// which are enforced by Cloudinary rather than by us.
///
/// Delivery URLs are public. They are long and effectively unguessable, but
/// unlike the Firebase Storage rules they are *not* access-controlled: anyone
/// given a media link can open it without being in the conversation. Message
/// text remains end-to-end encrypted; media never was, on either backend.
library;

class CloudinaryConfig {
  CloudinaryConfig._();

  /// Cloud name from the Cloudinary dashboard.
  static const String cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: 'pq237yil',
  );

  /// Name of an **unsigned** upload preset.
  static const String uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: 'chatflow_unsigned',
  );

  /// Whether real credentials have been supplied.
  static bool get isConfigured =>
      cloudName.isNotEmpty && uploadPreset.isNotEmpty;

  /// Upload endpoint for a Cloudinary resource type (`image`, `video`, `raw`).
  static Uri uploadUri(String resourceType) => Uri.parse(
        'https://api.cloudinary.com/v1_1/$cloudName/$resourceType/upload',
      );

  // ── Delivery transformations ──────────────────────────────────────────────
  //
  // Cloudinary resizes and re-encodes on the fly from the delivery URL, at no
  // cost and with no change to what was uploaded. Without this the app served
  // the untouched original everywhere: a 4 MB phone photo was downloaded in
  // full to fill a bubble a few hundred pixels wide.
  //
  // `f_auto` picks a modern format the device supports (usually WebP), and
  // `q_auto` picks a quality that looks the same but weighs far less.

  /// Inserts [transformation] into a Cloudinary delivery URL.
  ///
  /// Anything that isn't a Cloudinary URL is returned untouched, so media
  /// posted before the migration still loads.
  static String _withTransformation(String url, String transformation) {
    const marker = '/upload/';
    final index = url.indexOf(marker);
    if (index == -1 || !url.contains('res.cloudinary.com')) return url;
    return url.replaceFirst(marker, '$marker$transformation/');
  }

  /// Sized for a message bubble.
  static String thumbnail(String url) =>
      _withTransformation(url, 'f_auto,q_auto,w_600,c_limit');

  /// Sized for the full-screen viewer — still capped, since no phone screen
  /// needs a 12-megapixel decode.
  static String fullSize(String url) =>
      _withTransformation(url, 'f_auto,q_auto,w_1600,c_limit');

  /// A still frame from a video, for showing before playback starts.
  static String videoPoster(String url) {
    final poster = _withTransformation(url, 'so_0,f_auto,q_auto,w_600,c_limit');
    // Ask for the frame as an image rather than a video file.
    return poster.replaceFirst(RegExp(r'\.(mp4|mov|m4v|webm)$'), '.jpg');
  }
}
