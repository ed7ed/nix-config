// Session state machine and worker subprocess orchestration.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "." as Local

Item {
    id: root

    readonly property string workerBin: Quickshell.env("LINGUIST_SHELL_WORKER")
    readonly property var init: JSON.parse(Quickshell.env("LINGUIST_SHELL_SESSION"))

    readonly property string initialMode: init.mode
    readonly property bool canTranslate: "translate" in init.modes
    property bool canPaste: init.canPaste

    // States: "input" | "loading" | "preview" | "editing" | "unchanged" | "speak" | "error"
    property string uiState: (!init.text || init.startInInput) ? "input" : initialMode === "speak" ? "speak" : "loading"
    property string previousState: "preview"
    property string activeMode: initialMode === "translate" ? "translate" : "check"
    readonly property bool isCheck: activeMode === "check"
    readonly property bool isSpeaking: speakProcess.running
    readonly property bool canSpeak: init.modes[activeMode].canSpeak
    readonly property bool canSpeakInput: Boolean(init.modes[activeMode].canSpeakInput)
    readonly property bool canReset: init.canReset && activeMode === "translate"
    readonly property bool isBuffering: isSpeaking && !speechReady && (canSpeak || (isInputting && canSpeakInput))
    readonly property bool isInputting: uiState === "input"
    readonly property bool isEditing: uiState === "editing"
    readonly property bool isTextFocused: isInputting || isEditing
    readonly property bool isSpeakMode:
        uiState === "speak"
        || (isInputting && initialMode === "speak")
        || (isEditing && previousState === "speak")
    readonly property string titleText: isSpeakMode ? init.speakTitle : init.modes[activeMode].title

    property string diffMode: Local.Theme.defaultDiffMode
    property string checkPrompt: init.modes.check.prompt
    property string sourceText: init.text
    property string checkedText: ""
    property string replacementText: ""
    property string errorText: ""

    property bool isPlainView: false
    property bool speechReady: false
    property var highlightRange: null
    property int lineChangeCount: 0
    property int wordChangeCount: 0
    property var lineDiffRows: []
    property var wordDiffRows: []
    property var queryCache: ({})

    readonly property bool showHighlight:
        isSpeaking && canSpeak && highlightRange !== null
    readonly property var diffRows: (isPlainView || showHighlight)
        ? buildPlainRows(replacementText, showHighlight ? highlightRange : null)
        : (diffMode === "word" ? wordDiffRows : lineDiffRows)
    readonly property int changeCount: diffMode === "word" ? wordChangeCount : lineChangeCount
    readonly property bool hasPreviewRows: diffRows.length > 0

    property bool closing: false
    property bool committing: false

    readonly property bool isCompact:
        uiState === "loading"
        || uiState === "error"
        || (uiState === "unchanged" && !canSpeak && !canTranslate)

    signal focusCard()
    signal focusPromptEditor(string prompt)
    signal focusTextInput()
    signal resetDiffScroll()
    signal ensureDiffRowVisible(int rowIndex)

    function escapeHtml(s) {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/  /g, "&nbsp; ");
    }

    function buildPlainRows(text, hl) {
        const bg = Local.Theme.selectionBg;
        const fg = Local.Theme.selectionFg;
        let offset = 0;
        return text.split("\n").map(function(line) {
            const end = offset + line.length;
            let html;
            if (hl && hl.start < end && hl.end > offset) {
                const a = Math.max(0, hl.start - offset);
                const b = Math.min(line.length, hl.end - offset);
                html = escapeHtml(line.slice(0, a))
                    + '<span style="background-color: ' + bg + '; color: ' + fg + ';">'
                    + escapeHtml(line.slice(a, b)) + "</span>"
                    + escapeHtml(line.slice(b));
            } else {
                html = escapeHtml(line);
            }
            offset = end + 1;
            return { kind: "context", sign: " ", html: html || "&nbsp;" };
        });
    }

    function openSpeak(text) {
        root.sourceText = text;
        root.checkedText = text;
        root.activeMode = "check";
        const payload = { mode: "check", state: "speak", replacement: text };
        root.queryCache["check\0" + root.checkPrompt + "\0" + text] = payload;
        root.applyPayload(payload);
        root.speak();
    }

    function runQuery(targetMode, customPrompt, customText) {
        autoCloseTimer.stop();
        if (customText) {
            speakProcess.running = false;
            root.sourceText = customText;
            root.checkedText = "";
            root.queryCache = ({});
        }

        const mode = targetMode || root.activeMode;
        const spec = root.init.modes[mode];
        if (customPrompt) root.checkPrompt = customPrompt;
        const prompt = mode === "check" ? root.checkPrompt : spec.prompt;
        const text = mode === "translate" && root.checkedText ? root.checkedText : root.sourceText;
        root.activeMode = mode;

        const key = mode + "\0" + prompt + "\0" + text;
        if (root.queryCache[key]) {
            root.applyPayload(root.queryCache[key]);
            return;
        }

        queryProcess.outputBuffer = "";
        queryProcess.pendingKey = key;
        queryProcess.command = [
            root.workerBin, "_worker", "query",
            "--mode=" + mode,
            "--prompt=" + prompt,
            "--text=" + text
        ];
        root.uiState = "loading";
        root.focusCard();
        queryProcess.running = true;
    }

    function applyPayload(msg) {
        root.activeMode = msg.mode;
        if (msg.state === "error") {
            root.errorText = msg.message;
            root.uiState = "error";
            return;
        }

        if (msg.mode === "check") {
            if (msg.replacement !== root.checkedText) speakProcess.running = false;
            root.checkedText = msg.replacement;
        }
        root.replacementText = msg.replacement;

        if (!msg.rows_line) {
            root.isPlainView = true;
            root.uiState = msg.state;
            if (msg.state === "unchanged" && Local.Theme.autoClose) autoCloseTimer.restart();
        } else {
            root.isPlainView = false;
            root.lineChangeCount = msg.changes_line;
            root.wordChangeCount = msg.changes_word;
            root.lineDiffRows = msg.rows_line;
            root.wordDiffRows = msg.rows_word;
            root.uiState = "preview";
        }
        root.resetDiffScroll();
        Qt.callLater(root.focusCard);
    }

    function toggleDiffMode() {
        root.diffMode = root.diffMode === "line" ? "word" : "line";
    }

    function toggleTranslate() {
        root.runQuery(root.isCheck ? "translate" : "check", "", "");
    }

    function toggleSpeakProcess(text) {
        autoCloseTimer.stop();
        if (speakProcess.running) {
            speakProcess.running = false;
            return;
        }
        if (!text.trim()) return;
        root.speechReady = false;
        root.highlightRange = null;
        speakProcess.command = [root.workerBin, "_worker", "speak", "--text=" + text];
        speakProcess.running = true;
    }

    function speak() {
        if (!root.canSpeak) return;
        root.toggleSpeakProcess(root.replacementText);
    }

    function speakInput(text) {
        if (!root.canSpeakInput) return;
        root.toggleSpeakProcess(text);
    }

    function startEditing() {
        autoCloseTimer.stop();
        root.previousState = root.uiState;
        root.uiState = "editing";
        Qt.callLater(function() { root.focusPromptEditor(root.checkPrompt); });
    }

    function cancelEditing() {
        root.uiState = root.previousState;
        Qt.callLater(root.focusCard);
    }

    function reset() {
        if (!root.canReset) return;
        autoCloseTimer.stop();
        root.uiState = "input";
        queryProcess.running = false;
        speakProcess.running = false;
        root.activeMode = "translate";
        root.canPaste = false;
        root.sourceText = "";
        root.checkedText = "";
        root.replacementText = "";
        root.errorText = "";
        root.isPlainView = false;
        root.speechReady = false;
        root.highlightRange = null;
        root.lineChangeCount = 0;
        root.wordChangeCount = 0;
        root.lineDiffRows = [];
        root.wordDiffRows = [];
        root.queryCache = ({});
        root.resetDiffScroll();
        Qt.callLater(root.focusTextInput);
    }

    function stage(mode) {
        if (root.closing || root.committing) return;
        root.committing = true;
        stageProcess.command = [
            root.workerBin, "_worker", "stage",
            "--replacement=" + root.replacementText,
            "--mode=" + (root.canPaste ? mode : "copy")
        ];
        stageProcess.running = true;
    }

    function quit() {
        if (root.closing || root.committing) return;
        root.closing = true;
        autoCloseTimer.stop();
        queryProcess.running = false;
        speakProcess.running = false;
        quitTimer.restart();
    }

    Process {
        id: queryProcess
        property string outputBuffer: ""
        property string pendingKey: ""

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) { queryProcess.outputBuffer += line + "\n"; }
        }

        onRunningChanged: {
            if (!running && !root.closing && root.uiState === "loading") {
                const msg = JSON.parse(outputBuffer);
                if (msg.state !== "error") root.queryCache[pendingKey] = msg;
                root.applyPayload(msg);
            }
        }
    }

    Process {
        id: speakProcess

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                if (!line) return;
                root.speechReady = true;
                if (!root.init.follow) return;
                const ev = JSON.parse(line);
                root.highlightRange = ev;
                if (!root.isInputting) {
                    root.ensureDiffRowVisible(root.replacementText.slice(0, ev.start).split("\n").length - 1);
                }
            }
        }

        onRunningChanged: if (!running) root.highlightRange = null
    }

    Process {
        id: stageProcess
        onRunningChanged: if (!running && root.committing) Qt.quit()
    }

    Timer {
        id: autoCloseTimer
        interval: Local.Theme.autoCloseMs
        onTriggered: root.quit()
    }

    Timer {
        id: quitTimer
        interval: 190
        onTriggered: Qt.quit()
    }
}
