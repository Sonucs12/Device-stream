/// These headers distinguish viewing from saving in updated DeviceStream
/// clients. Viewing still transfers bytes; this is not DRM.
const downloadPermissionHeader = 'x-devicestream-downloads';
const mediaPreviewHeader = 'x-devicestream-preview';
const downloadDeniedMessage = 'The sharing device has disabled downloads.';
