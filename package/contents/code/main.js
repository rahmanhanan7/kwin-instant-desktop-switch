// Switch desktops instantly from the keyboard by briefly unloading the
// Slide effect, switching, then loading it again. Touchpad gestures and
// Meta+Alt+scroll still use Slide normally.
const SVC = "org.kde.KWin", PATH = "/Effects", IFACE = "org.kde.kwin.Effects";

function instantSwitch(n) {
    const target = workspace.desktops[n - 1];
    if (!target || target === workspace.currentDesktop) return;
    callDBus(SVC, PATH, IFACE, "isEffectLoaded", "slide", function (loaded) {
        if (!loaded) { workspace.currentDesktop = target; return; }
        callDBus(SVC, PATH, IFACE, "unloadEffect", "slide", function () {
            workspace.currentDesktop = target;
            callDBus(SVC, PATH, IFACE, "loadEffect", "slide");
        });
    });
}

for (let i = 1; i <= 9; i++) {
    registerShortcut("Instant Switch to Desktop " + i,
                     "Instant Switch to Desktop " + i + " (no animation)",
                     "", function () { instantSwitch(i); });
}
