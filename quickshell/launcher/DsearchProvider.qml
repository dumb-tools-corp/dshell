import QtQuick
import Quickshell
import Quickshell.Io

// HTTP/SSE client for `dsearch serve` using XMLHttpRequest (zero per-keystroke subprocesses).
// Handles 120ms debounced `/api/launcher` queries with xhr.abort(), `/api/preview`
// lookups, and progressive SSE `/api/answer/stream` for `!ask` RAG answers.
Item {
    id: provider

    readonly property string apiBase: "http://127.0.0.1:17891"
    readonly property string dsearchBin: "dsearch"
    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string dsearchStateDir: homeDir + "/.local/state/dsearch"
    readonly property string tokenPath: dsearchStateDir + "/dsearch-api-token"

    property string apiToken: ""
    property string answerModel: "dsearch"
    property bool semanticSearchEnabled: false

    // Compact launcher search results from GET /api/launcher
    property var results: []
    property string activeQuery: ""
    property string activeFilter: ""
    property bool searching: false

    // Streamed RAG state from GET /api/answer/stream (SSE)
    property string ragQuery: ""
    property string ragStatus: "idle" // idle | retrieving | thinking | streaming | ready | no_context | error
    property string ragAnswer: ""
    property var ragSources: []
    property string ragError: ""
    property bool ragStreaming: false

    // Internal XHR handles & pending debounced parameters
    property var _searchXhr: null
    property var _previewXhr: null
    property var _ragXhr: null
    property int _ragCursor: 0
    property string _ragBuffer: ""
    property string _pendingQuery: ""
    property string _pendingFilter: ""
    property int _pendingLimit: 14

    signal searchUpdated()
    signal ragUpdated()

    FileView {
        id: tokenFile
        path: provider.tokenPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            provider.apiToken = String(text() || "").trim();
            provider.loadConfig();
        }
        onLoadFailed: provider.apiToken = ""
    }

    Timer {
        id: searchDebounce
        interval: 120
        repeat: false
        onTriggered: provider._executeSearch()
    }

    function _makeXhr(method, path) {
        const xhr = new XMLHttpRequest();
        xhr.open(method, apiBase + path);
        if (apiToken.length > 0) {
            xhr.setRequestHeader("Authorization", "Bearer " + apiToken);
        }
        return xhr;
    }

    function loadConfig() {
        if (apiToken.length === 0) return;
        const xhr = _makeXhr("GET", "/api/settings");
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const parsed = JSON.parse(xhr.responseText);
                    provider.semanticSearchEnabled = !!(parsed.settings &&
                        parsed.settings.indexing &&
                        parsed.settings.indexing.embeddings_enabled);
                    const model = parsed.settings && parsed.settings.answer && parsed.settings.answer.model;
                    provider.answerModel = model ? String(model) : "dsearch";
                } catch (e) {
                    console.warn("dsearch provider: failed parsing /api/settings:", e);
                }
            }
        };
        xhr.send();
    }

    function abortSearch() {
        searchDebounce.stop();
        if (_searchXhr) {
            try { _searchXhr.abort(); } catch (e) {}
            _searchXhr = null;
        }
        searching = false;
    }

    function abortPreview() {
        if (_previewXhr) {
            try { _previewXhr.abort(); } catch (e) {}
            _previewXhr = null;
        }
    }

    function abortRag() {
        if (_ragXhr) {
            try { _ragXhr.abort(); } catch (e) {}
            _ragXhr = null;
        }
        _ragCursor = 0;
        _ragBuffer = "";
        ragStreaming = false;
    }

    function abortAll() {
        abortSearch();
        abortPreview();
        abortRag();
    }

    function clearSearch() {
        abortSearch();
        results = [];
        activeQuery = "";
        activeFilter = "";
        searchUpdated();
    }

    function scheduleSearch(rawQuery, filterPrefix, limit) {
        const q = String(rawQuery || "").trim();
        const f = String(filterPrefix || "").trim();
        const lim = limit || 14;

        // Abort stale in-flight request immediately on every new keystroke.
        if (_searchXhr) {
            try { _searchXhr.abort(); } catch (e) {}
            _searchXhr = null;
        }

        if (q.length < 2 && f.length === 0) {
            searchDebounce.stop();
            searching = false;
            results = [];
            activeQuery = q;
            activeFilter = f;
            searchUpdated();
            return;
        }

        _pendingQuery = q;
        _pendingFilter = f;
        _pendingLimit = lim;
        searching = true;
        searchDebounce.restart();
    }

    function _executeSearch() {
        const q = _pendingQuery;
        const f = _pendingFilter;
        const lim = _pendingLimit;
        const combined = f.length > 0 ? (q.length > 0 ? (f + " " + q) : f) : q;
        if (combined.length === 0) {
            searching = false;
            results = [];
            searchUpdated();
            return;
        }

        // Default launcher typing stays on fast lexical/BM25 (`semantic=false`).
        const url = "/api/launcher?q=" + encodeURIComponent(combined)
                  + "&limit=" + encodeURIComponent(String(lim))
                  + "&semantic=false";

        const xhr = _makeXhr("GET", url);
        _searchXhr = xhr;
        xhr.onreadystatechange = function () {
            if (xhr !== provider._searchXhr) return;
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            provider._searchXhr = null;
            provider.searching = false;
            provider.activeQuery = q;
            provider.activeFilter = f;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const parsed = JSON.parse(xhr.responseText);
                    provider.results = Array.isArray(parsed.results) ? parsed.results : [];
                } catch (e) {
                    provider.results = [];
                }
            } else if (xhr.status !== 0) {
                provider.results = [];
            }
            provider.searchUpdated();
        };
        xhr.send();
    }

    function fetchPreview(item, callback) {
        abortPreview();
        if (!item) {
            if (callback) callback(null);
            return;
        }
        const kind = encodeURIComponent(String(item.kind || "file"));
        const id = encodeURIComponent(String(item.id || item.path || ""));
        const path = encodeURIComponent(String(item.path || ""));
        const xhr = _makeXhr("GET", "/api/preview?kind=" + kind + "&id=" + id + "&path=" + path);
        _previewXhr = xhr;
        xhr.onreadystatechange = function () {
            if (xhr !== provider._previewXhr) return;
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            provider._previewXhr = null;
            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    if (callback) callback(JSON.parse(xhr.responseText));
                    return;
                } catch (e) {}
            }
            if (callback) callback(null);
        };
        xhr.send();
    }

    function _parseSseFrames(textChunk) {
        _ragBuffer += textChunk.replace(/\r\n/g, "\n");
        let idx;
        while ((idx = _ragBuffer.indexOf("\n\n")) !== -1) {
            const frame = _ragBuffer.slice(0, idx);
            _ragBuffer = _ragBuffer.slice(idx + 2);
            _handleSseFrame(frame);
        }
    }

    function _handleSseFrame(frame) {
        if (!frame || frame.trim().length === 0) return;
        let eventName = "message";
        const dataLines = [];
        const lines = frame.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (line.indexOf("event:") === 0) eventName = line.slice(6).trim();
            else if (line.indexOf("data:") === 0) dataLines.push(line.slice(5).trim());
        }
        if (dataLines.length === 0) return;
        let payload = null;
        try {
            payload = JSON.parse(dataLines.join("\n"));
        } catch (e) {
            return;
        }

        if (eventName === "sources") {
            provider.ragSources = Array.isArray(payload.sources) ? payload.sources : [];
            if (provider.ragStatus === "retrieving") {
                provider.ragStatus = provider.ragSources.length > 0 ? "streaming" : "retrieving";
            }
            provider.ragUpdated();
        } else if (eventName === "thinking") {
            provider.ragStatus = "thinking";
            provider.ragUpdated();
        } else if (eventName === "delta") {
            provider.ragStatus = "streaming";
            provider.ragAnswer = provider.ragAnswer + String(payload.text || "");
            provider.ragUpdated();
        } else if (eventName === "done") {
            if (Array.isArray(payload.sources) && payload.sources.length > 0) {
                provider.ragSources = payload.sources;
            }
            if (payload.status === "ready") {
                provider.ragStatus = "ready";
                if (payload.answer) provider.ragAnswer = String(payload.answer);
            } else if (payload.status === "no_context") {
                provider.ragStatus = "no_context";
            } else {
                provider.ragStatus = "error";
                provider.ragError = String(payload.error || "Model unavailable");
            }
            provider.ragStreaming = false;
            provider.ragUpdated();
        } else if (eventName === "error") {
            provider.ragStatus = "error";
            provider.ragError = String(payload.error || "RAG generation failed");
            provider.ragStreaming = false;
            provider.ragUpdated();
        }
    }

    function startRagStream(question) {
        const q = String(question || "").trim();
        abortRag();
        if (q.length < 3) {
            ragQuery = q;
            ragStatus = "idle";
            ragAnswer = "";
            ragSources = [];
            ragError = "";
            ragUpdated();
            return;
        }

        ragQuery = q;
        ragStatus = "retrieving";
        ragAnswer = "";
        ragSources = [];
        ragError = "";
        ragStreaming = true;
        _ragCursor = 0;
        _ragBuffer = "";
        ragUpdated();

        const url = "/api/answer/stream?q=" + encodeURIComponent(q) + "&grounding=true";
        const xhr = _makeXhr("GET", url);
        xhr.setRequestHeader("Accept", "text/event-stream");
        _ragXhr = xhr;

        xhr.onreadystatechange = function () {
            if (xhr !== provider._ragXhr) return;
            if (xhr.readyState === XMLHttpRequest.LOADING || xhr.readyState === XMLHttpRequest.DONE) {
                const full = xhr.responseText || "";
                if (full.length > provider._ragCursor) {
                    const delta = full.slice(provider._ragCursor);
                    provider._ragCursor = full.length;
                    provider._parseSseFrames(delta);
                }
            }
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (provider._ragBuffer.trim().length > 0) {
                    provider._handleSseFrame(provider._ragBuffer);
                    provider._ragBuffer = "";
                }
                provider._ragXhr = null;
                if (xhr.status < 200 || xhr.status >= 300) {
                    if (xhr.status !== 0 && provider.ragStatus !== "error") {
                        provider.ragStatus = "error";
                        provider.ragError = "dsearch serve returned HTTP " + xhr.status;
                    }
                }
                provider.ragStreaming = false;
                provider.ragUpdated();
            }
        };
        xhr.send();
    }
}
