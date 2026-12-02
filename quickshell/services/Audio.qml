pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Single source of truth for PipeWire audio devices, per-app streams, and volume helpers.
// Shared across VolumeModule, AudioPanel (VolumePopup + SettingsPopup), and SettingsPopup sliders.
Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var allNodes: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []

    readonly property var outputDevices: {
        const out = [];
        for (let i = 0; i < allNodes.length; i++) {
            const n = allNodes[i];
            if (n && n.audio && n.isSink && !n.isStream) out.push(n);
        }
        return out;
    }

    readonly property var inputDevices: {
        const out = [];
        for (let i = 0; i < allNodes.length; i++) {
            const n = allNodes[i];
            if (n && n.audio && !n.isSink && !n.isStream) out.push(n);
        }
        return out;
    }

    readonly property var appStreams: {
        const out = [];
        for (let i = 0; i < allNodes.length; i++) {
            const n = allNodes[i];
            if (n && n.audio && n.isStream && n.isSink) out.push(n);
        }
        return out;
    }

    readonly property var trackedNodes: {
        const out = [];
        if (sink) out.push(sink);
        if (source) out.push(source);
        for (let i = 0; i < outputDevices.length; i++) out.push(outputDevices[i]);
        for (let i = 0; i < inputDevices.length; i++) out.push(inputDevices[i]);
        for (let i = 0; i < appStreams.length; i++) out.push(appStreams[i]);
        return out;
    }

    // Bind every active PipeWire node once globally so volume/mute stay live everywhere.
    PwObjectTracker {
        objects: root.trackedNodes
    }

    readonly property real sinkVolume: (sink && sink.audio) ? sink.audio.volume : 0.0
    readonly property bool sinkMuted: !!(sink && sink.audio && sink.audio.muted)
    readonly property real sourceVolume: (source && source.audio) ? source.audio.volume : 0.0
    readonly property bool sourceMuted: !!(source && source.audio && source.audio.muted)

    readonly property string volumeIcon: {
        if (sinkMuted) return "";
        if (sinkVolume <= 0.01) return "";
        if (sinkVolume < 0.5) return "";
        return "";
    }

    readonly property string micIcon: sourceMuted ? "󰍭" : "󰍬"

    property bool overAmplification: false
    property real maxVolume: overAmplification ? 1.5 : 1.0
    readonly property real effectiveMaxVolume: Math.max(1.0, Math.min(1.5, Number(maxVolume) || 1.0))

    function nodeLabel(node, fallback) {
        if (!node) return fallback;
        const p = node.properties || ({});
        return String(p["application.name"] || node.nickname || node.description || node.name || fallback);
    }

    function setNodeVolume(node, v) {
        if (!node || !node.audio) return;
        const clamped = Math.max(0.0, Math.min(root.effectiveMaxVolume, Number(v)));
        if (clamped > 0) node.audio.muted = false;
        node.audio.volume = clamped;
    }

    function toggleNodeMute(node) {
        if (!node || !node.audio) return;
        node.audio.muted = !node.audio.muted;
    }

    function stepSinkVolume(delta) {
        if (!sink || !sink.audio) return;
        const d = Number(delta) || 0;
        const next = Math.max(0.0, Math.min(root.effectiveMaxVolume, sink.audio.volume + d));
        if (d > 0 && next > 0 && sink.audio.muted) {
            sink.audio.muted = false;
        }
        sink.audio.volume = next;
    }

    function setDefaultOutput(node) {
        if (node) Pipewire.preferredDefaultAudioSink = node;
    }

    function cycleOutputDevice() {
        const devs = outputDevices;
        if (!devs || devs.length < 2) return false;
        let idx = -1;
        for (let i = 0; i < devs.length; i++) {
            if (sink && devs[i].id === sink.id) { idx = i; break; }
        }
        const next = devs[(idx + 1) % devs.length];
        setDefaultOutput(next);
        Notify.status("Output: " + nodeLabel(next, "Audio Device"));
        return true;
    }

    function setDefaultInput(node) {
        if (node) Pipewire.preferredDefaultAudioSource = node;
    }
}
