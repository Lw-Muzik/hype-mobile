package x.a.zix;

import androidx.core.content.FileProvider;

/**
 * Hands a picture to the share sheet. A class of its own so a plugin's
 * FileProvider entry cannot collide with this one when manifests are merged.
 */
public class ShareFileProvider extends FileProvider {}
