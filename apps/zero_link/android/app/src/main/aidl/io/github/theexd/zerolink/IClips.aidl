package io.github.theexd.zerolink;

import android.os.ParcelFileDescriptor;

interface IClips {
    /** What another app copied, and when: a text or a picture. Neither stands for all that is not sent. */
    void copied(long time, String text, in ParcelFileDescriptor picture);
}
