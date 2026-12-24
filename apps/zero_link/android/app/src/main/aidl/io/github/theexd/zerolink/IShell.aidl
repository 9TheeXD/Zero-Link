package io.github.theexd.zerolink;

import android.view.InputEvent;

interface IShell {
    boolean inject(in InputEvent event, boolean wait) = 1;

    /** Shizuku calls it by this number when the service has to end. */
    void destroy() = 16777114;
}
