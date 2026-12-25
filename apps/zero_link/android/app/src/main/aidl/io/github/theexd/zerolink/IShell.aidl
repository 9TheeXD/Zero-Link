package io.github.theexd.zerolink;

import android.view.InputEvent;
import io.github.theexd.zerolink.IClips;

interface IShell {
    boolean inject(in InputEvent event, boolean wait) = 1;

    /** Tells of every copy until it is called with null. False if it cannot. */
    boolean watch(IClips clips) = 2;

    /** Shizuku calls it by this number when the service has to end. */
    void destroy() = 16777114;
}
