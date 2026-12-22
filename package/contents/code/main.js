// Switch desktops instantly from the keyboard by briefly unloading the
// Slide effect, switching, then loading it again. Touchpad gestures and
// Meta+Alt+scroll still use Slide normally.
const SVC = "org.kde.KWin", PATH = "/Effects", IFACE = "org.kde.kwin.Effects";

let switching = false;
let pendingTarget = null;

function finishCycle() {
    const next = pendingTarget;
    pendingTarget = null;
    switching = false;
    if (next && next !== workspace.currentDesktop) {
        runSwitch(next);
    }
}

function unloadAndSwitch(target) {
    callDBus(SVC, PATH, IFACE, "unloadEffect", "slide", function () {
        const next = pendingTarget || target;
        pendingTarget = null;
        try {
            if (next && next !== workspace.currentDesktop) {
                workspace.currentDesktop = next;
            }
        } finally {
            callDBus(SVC, PATH, IFACE, "loadEffect", "slide", function (ok) {
                if (!ok) {
                    callDBus(SVC, PATH, IFACE, "loadEffect", "slide", function (ok2) {
                        if (!ok2 && typeof console !== "undefined" && console.warn) {
                            console.warn("instantdesktopswitch: failed to reload 'slide' effect");
                        }
                        finishCycle();
                    });
                    return;
                }
                finishCycle();
            });
        }
    });
}

function runSwitch(target) {
    switching = true;
    callDBus(SVC, PATH, IFACE, "isEffectLoaded", "slide", function (loaded) {
        if (!loaded) {
            try {
                const next = pendingTarget || target;
                pendingTarget = null;
                if (next && next !== workspace.currentDesktop) {
                    workspace.currentDesktop = next;
                }
            } finally {
                finishCycle();
            }
            return;
        }
        unloadAndSwitch(target);
    });
}

function instantSwitch(n) {
    const target = workspace.desktops[n - 1];
    if (!target) return;
    if (switching) {
        pendingTarget = target;
        return;
    }
    if (target === workspace.currentDesktop) return;
    runSwitch(target);
}

for (let i = 1; i <= 9; i++) {
    registerShortcut("Instant Switch to Desktop " + i,
                     "Instant Switch to Desktop " + i + " (no animation)",
                     "", function () { instantSwitch(i); });
}
