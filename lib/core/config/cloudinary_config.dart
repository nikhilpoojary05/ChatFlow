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
    defaultValue: 'YOUR_CLOUD_NAME',
  );

  /// Name of an **unsigned** upload preset.
  static const String uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: 'YOUR_UPLOAD_PRESET',
  );

  /// Whether real credentials have been supplied.
  static bool get isConfigured =>
      cloudName != 'YOUR_CLOUD_NAME' && uploadPreset != 'YOUR_UPLOAD_PRESET';

  /// Upload endpoint for a Cloudinary resource type (`image`, `video`, `raw`).
  static Uri uploadUri(String resourceType) => Uri.parse(
        'https://api.cloudinary.com/v1_1/$cloudName/$resourceType/upload',
      );
}
