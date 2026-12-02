import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import ".."

// Monitors battery state via Battery.qml (UPower) and drives low/critical alerts:
//   - Below 15% while discharging: shows a one-shot low-battery notification.
//   - At or below 5% while discharging: starts a 30-second critical notification
//     with a smoothly emptying progress bar, then suspends the laptop (keeping
//     all open apps intact) unless cancelled or plugged in.
//
// IPC helpers:
//   qs ipc call battery status
//   qs ipc call battery testLow
//   qs ipc call battery testCritical
//   qs ipc call battery cancel
Scope {
    id: root

    required property var notifications

    readonly property int lowThreshold: 15
    readonly property int criticalThreshold: 5
    readonly property int countdownTotalMs: 30000
    readonly property int tickIntervalMs: 100

    property bool ready: false
    property bool lowNotified: false
    property bool criticalTriggered: false
    property bool criticalCancelled: false
    property bool countdownActive: false
    property bool countdownDryRun: false
    property bool sleepInProgress: false
    property double countdownStartMs: 0
    property int lastDisplayedSec: -1
    property int _lastAutoPlugged: -1
    property bool _lastAutoLow: false
    property string _lastAutoProfile: ""

    function evaluateAutoPowerProfile(forceApply) {
        if (!Config.autoPowerProfile || !Battery.hasBattery) {
            root._lastAutoPlugged = -1;
            root._lastAutoLow = false;
            return;
        }
        const isPlugged = Battery.plugged ? 1 : 0;
        const lowThresh = Math.max(5, Math.min(60, Number(Config.lowBatteryPowerSaverThreshold) || 20));
        const isLow = !Battery.plugged && Battery.percentage > 0 && Battery.percentage <= lowThresh;
        const stateChanged = (root._lastAutoPlugged !== isPlugged) || (isLow && !root._lastAutoLow);
        if (!forceApply && !stateChanged) return;

        root._lastAutoPlugged = isPlugged;
        root._lastAutoLow = isLow;

        const target = Battery.plugged
            ? (Config.acPowerProfile || "balanced")
            : (isLow ? "power-saver" : (Config.batteryPowerProfile || "power-saver"));

        if (target && target !== Battery.powerProfile) {
            root._lastAutoProfile = target;
            Battery.setPowerProfile(target);
            Notify.status("Auto power profile → " + target + (Battery.plugged ? " (AC)" : (isLow ? " (low battery)" : " (battery)")));
        }
    }

    // UPowerDeviceState: 2 discharging, 3 empty, 6 pending discharge
    readonly property bool discharging: Battery.hasBattery
                                        && !Battery.plugged
                                        && (Battery.state === 2 || Battery.state === 3 || Battery.state === 6)

    // Guard against uninitialized 0% readings during UPower startup.
    readonly property bool validReading: Battery.hasBattery
                                         && !!Battery.dev
                                         && (Battery.dev.energyCapacity > 0 || Battery.percentage > 0 || Battery.state === 3)

    function formatTime(seconds) {
        if (!seconds || seconds <= 0) return "";
        const hrs = Math.floor(seconds / 3600);
        const mins = Math.floor((seconds % 3600) / 60);
        if (hrs > 0) return hrs + "h " + mins + "m";
        return mins + "m";
    }

    function showLowNotification(isTest) {
        if (!root.notifications) return;
        const pct = isTest
                    ? ((Battery.hasBattery && Battery.percentage < root.lowThreshold && Battery.percentage > 0) ? Battery.percentage : 14)
                    : Battery.percentage;
        const tte = (!isTest && Battery.dev && Battery.dev.timeToEmpty > 0)
                    ? root.formatTime(Battery.dev.timeToEmpty)
                    : "";
        const body = tte.length > 0
                     ? ("~" + tte + " left. Plug in charger.")
                     : "Plug in your charger soon.";

        root.notifications.upsertLocal({
            key: "battery-low",
            appName: "Battery",
            summary: "Low Battery (" + pct + "%)",
            body: body,
            glyph: "󰁺",
            urgency: NotificationUrgency.Normal,
            value: -1,
            timeout: 10000,
            bypassDnd: true
        });
    }

    function countdownSummary(dryRun) {
        if (dryRun) return "Battery 5% (Test)";
        return "Battery at " + Battery.percentage + "%";
    }

    function countdownBody(secLeft) {
        return "Sleeping in " + secLeft + "s.\nPlug in charger to cancel.";
    }

    function startCountdown(dryRun) {
        if (!root.notifications) return;
        dryRunClearTimer.stop();
        resumeRecheckTimer.stop();
        root.notifications.closeLocal("battery-low");

        root.countdownDryRun = !!dryRun;
        root.countdownActive = true;
        root.countdownStartMs = Date.now();
        root.lastDisplayedSec = Math.ceil(root.countdownTotalMs / 1000);

        root.notifications.upsertLocal({
            key: "battery-critical",
            appName: "Battery",
            summary: root.countdownSummary(root.countdownDryRun),
            body: root.countdownBody(root.lastDisplayedSec),
            glyph: "󰂃",
            urgency: NotificationUrgency.Critical,
            value: 100.0,
            timeout: 0,
            bypassDnd: true,
            ignoreDefaultClick: true,
            actions: [{ id: "cancel", text: "Cancel" }],
            onAction: function (id) {
                if (id === "cancel") root.cancelCountdown("Sleep cancelled", true);
            },
            onDismiss: function () {
                root.cancelCountdown("Sleep cancelled", true);
            }
        });

        countdownTimer.restart();
    }

    function syncCancelledFromRuntime() {
        if (!RuntimeState.isLoaded) return;
        if (RuntimeState.get("battery_critical_cancelled", false)) {
            root.criticalCancelled = true;
            root.criticalTriggered = true;
        }
    }

    function cancelCountdown(reason, showToast) {
        resumeRecheckTimer.stop();
        const isCharger = !!(reason && String(reason).toLowerCase().includes("charger"));
        if (!root.countdownActive) return;
        const wasDryRun = root.countdownDryRun;
        countdownTimer.stop();
        root.countdownActive = false;
        root.countdownDryRun = false;
        root.lastDisplayedSec = -1;

        if (!wasDryRun && !isCharger) {
            root.criticalCancelled = true;
            root.criticalTriggered = true;
            RuntimeState.set("battery_critical_cancelled", true, true);
        }

        if (root.notifications) {
            root.notifications.closeLocal("battery-critical");
            if (showToast) {
                root.notifications.upsertLocal({
                    key: "battery-status",
                    appName: "Battery",
                    summary: reason || "Sleep cancelled",
                    body: wasDryRun ? "Test countdown stopped." : "Auto-sleep aborted.",
                    glyph: isCharger ? "󰂄" : "󰁺",
                    urgency: NotificationUrgency.Low,
                    value: -1,
                    timeout: 3000,
                    bypassDnd: true
                });
            }
        }
    }

    function finishCountdown() {
        countdownTimer.stop();
        const dryRun = root.countdownDryRun;
        root.countdownActive = false;
        root.countdownDryRun = false;
        root.lastDisplayedSec = -1;

        if (!dryRun && !root.discharging) {
            if (root.notifications) root.notifications.closeLocal("battery-critical");
            return;
        }

        if (root.notifications) {
            root.notifications.upsertLocal({
                key: "battery-critical",
                appName: "Battery",
                summary: dryRun ? "Test Complete" : "Sleeping Now",
                body: dryRun ? "Dry run finished." : "Suspending now...",
                glyph: "󰂃",
                urgency: NotificationUrgency.Critical,
                value: 0,
                timeout: 0,
                bypassDnd: true,
                ignoreDefaultClick: true,
                actions: []
            });
        }

        if (dryRun) {
            dryRunClearTimer.restart();
            return;
        }

        root.sleepInProgress = true;
        gracefulSleepProc.running = true;
    }

    function evaluate() {
        if (!root.ready || !root.validReading) return;

        root.evaluateAutoPowerProfile(false);

        // Auto-restore 80% charge limit once a one-shot 100% top-up finishes.
        if (Battery.topUpOnce && (Battery.full || Battery.percentage >= 99)) {
            Battery.completeTopUpOnce();
        }

        if (Battery.plugged) {
            if (root.countdownActive && !root.countdownDryRun) {
                root.cancelCountdown("Charger connected", true);
            }
            if (root.notifications) root.notifications.closeLocal("battery-low");
            root.lowNotified = false;
            root.criticalTriggered = false;
            if (root.criticalCancelled || RuntimeState.get("battery_critical_cancelled", false)) {
                root.criticalCancelled = false;
                RuntimeState.set("battery_critical_cancelled", null, true);
            }
            return;
        }

        if (!root.discharging) return;

        const pct = Battery.percentage;

        // Hysteresis against tiny battery readout jitter while discharging.
        // Once the user explicitly cancels a low-battery sleep, do NOT re-arm until charger is connected.
        if (pct >= root.lowThreshold + 2) root.lowNotified = false;
        if (pct > root.criticalThreshold + 1 && !root.countdownActive && !root.criticalCancelled) root.criticalTriggered = false;

        // Critical threshold: <= 5% -> 30-second countdown, then sleep (apps kept open).
        if (pct <= root.criticalThreshold) {
            root.lowNotified = true;
            if (!root.criticalTriggered && !root.criticalCancelled && !root.countdownActive && !root.sleepInProgress) {
                root.criticalTriggered = true;
                root.startCountdown(false);
            }
            return;
        }

        // Low threshold: < 15% -> one-shot low battery notification.
        if (pct < root.lowThreshold && !root.lowNotified) {
            root.lowNotified = true;
            root.showLowNotification(false);
        }
    }

    Timer {
        id: startupTimer
        interval: 2000
        repeat: false
        running: true
        onTriggered: {
            root.syncCancelledFromRuntime();
            root.ready = true;
            root.evaluate();
        }
    }

    Timer {
        id: countdownTimer
        interval: root.tickIntervalMs
        repeat: true
        running: false
        onTriggered: {
            if (!root.countdownActive) {
                stop();
                return;
            }
            if (!root.countdownDryRun && !root.discharging) {
                root.cancelCountdown("Charger connected", true);
                return;
            }

            const elapsed = Date.now() - root.countdownStartMs;
            const remainingMs = Math.max(0, root.countdownTotalMs - elapsed);
            const pctRemaining = (remainingMs / root.countdownTotalMs) * 100.0;
            const secLeft = Math.ceil(remainingMs / 1000.0);

            if (remainingMs <= 0) {
                root.finishCountdown();
                return;
            }

            if (root.notifications) {
                if (secLeft !== root.lastDisplayedSec) {
                    root.lastDisplayedSec = secLeft;
                    root.notifications.updateLocal("battery-critical", {
                        summary: root.countdownSummary(root.countdownDryRun),
                        body: root.countdownBody(secLeft),
                        value: pctRemaining
                    });
                } else {
                    root.notifications.updateLocal("battery-critical", {
                        value: pctRemaining
                    });
                }
            }
        }
    }

    Timer {
        id: dryRunClearTimer
        interval: 2500
        repeat: false
        onTriggered: {
            if (root.notifications) root.notifications.closeLocal("battery-critical");
        }
    }

    // After resuming from suspend, re-arm if still unplugged at <= 5% so the
    // laptop does not drain to 0% if woken without connecting power.
    Timer {
        id: resumeRecheckTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (root.discharging && Battery.percentage <= root.criticalThreshold && !root.criticalCancelled && !root.countdownActive && !root.sleepInProgress) {
                root.criticalTriggered = false;
                root.evaluate();
            }
        }
    }

    Process {
        id: gracefulSleepProc
        command: ["/bin/bash", Quickshell.shellPath("scripts/graceful_sleep.sh")]
        onExited: (exitCode) => {
            root.sleepInProgress = false;
            if (root.notifications) root.notifications.closeLocal("battery-critical");
            if (exitCode === 0) resumeRecheckTimer.restart();
        }
    }

    Connections {
        target: Battery
        function onPercentageChanged() { root.evaluate(); }
        function onPluggedChanged() { root.evaluate(); }
        function onStateChanged() { root.evaluate(); }
        function onHasBatteryChanged() { root.evaluate(); }
    }

    Connections {
        target: RuntimeState
        function onIsLoadedChanged() {
            root.syncCancelledFromRuntime();
            if (root.ready) root.evaluate();
        }
    }

    Connections {
        target: Config
        function onAutoPowerProfileChanged() { if (root.ready) root.evaluateAutoPowerProfile(true); }
        function onAcPowerProfileChanged() { if (root.ready) root.evaluateAutoPowerProfile(true); }
        function onBatteryPowerProfileChanged() { if (root.ready) root.evaluateAutoPowerProfile(true); }
        function onLowBatteryPowerSaverThresholdChanged() { if (root.ready) root.evaluateAutoPowerProfile(true); }
    }

    IpcHandler {
        target: "battery"
        function status(): string {
            return JSON.stringify({
                hasBattery: Battery.hasBattery,
                percentage: Battery.percentage,
                plugged: Battery.plugged,
                discharging: root.discharging,
                lowThreshold: root.lowThreshold,
                criticalThreshold: root.criticalThreshold,
                lowNotified: root.lowNotified,
                criticalTriggered: root.criticalTriggered,
                criticalCancelled: root.criticalCancelled,
                countdownActive: root.countdownActive,
                sleepInProgress: root.sleepInProgress
            });
        }
        function testLow(): void { root.showLowNotification(true); }
        function testCritical(): void { root.startCountdown(true); }
        function cancel(): void { root.cancelCountdown("Sleep cancelled", true); }
    }
}
