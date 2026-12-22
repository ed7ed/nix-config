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
    readonly property bool canTranslate: "translate" in init.actions
    readonly property bool canPaste: init.canPaste

    // States: "input" | "loading" | "preview" | "editing" | "unchanged" | "speech" | "error"
    property string uiState: !init.text ? "input" : initialMode === "speech" ? "speech" : "loading"
    property string previousState: "preview"
    property string activeAction: initialMode === "translate" ? "translate" : "grammar"
    readonly property bool isGrammar: activeAction === "grammar"
    readonly property bool isSpeaking: speakProcess.running
    readonly property bool canSpeak: init.actions[activeAction].canSpeak
    readonly property bool canReset: init.actions[activeAction].canReset
    readonly property bool isBuffering: isSpeaking && !speechReady && canSpeak
    readonly property bool isInputting: uiState === "input"
    readonly property bool isEditing: uiState === "editing"
    readonly property bool isTextFocused: isInputting || isEditing
    readonly property bool isSpeechMode:
        uiState === "speech"
        || (isInputting && initialMode === "speech")
        || (isEditing && previousState === "speech")
    readonly property string titleText: isSpeechMode ? "English speech" : init.actions[activeAction].title

    property string diffMode: Local.Theme.defaultDiffMode
    property string grammarPrompt: init.actions.grammar.prompt
    property string sourceText: init.text
    property string grammarText: ""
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

    function openSpeech(text) {
        root.sourceText = text;
        root.grammarText = text;
        root.activeAction = "grammar";
        const payload = { action: "grammar", state: "speech", replacement: text };
        root.queryCache["grammar\0" + root.grammarPrompt + "\0" + text] = payload;
        root.applyPayload(payload);
        root.speak();
    }

    function runQuery(targetAction, customPrompt, customText) {
        autoCloseTimer.stop();
        if (customText) {
            root.sourceText = customText;
            root.grammarText = "";
            root.queryCache = ({});
        }

        const action = targetAction || root.activeAction;
        const spec = root.init.actions[action];
        if (customPrompt) root.grammarPrompt = customPrompt;
        const prompt = action === "grammar" ? root.grammarPrompt : spec.prompt;
        const text = action === "translate" && root.grammarText ? root.grammarText : root.sourceText;
        root.activeAction = action;

        const key = action + "\0" + prompt + "\0" + text;
        if (root.queryCache[key]) {
            root.applyPayload(root.queryCache[key]);
            return;
        }

        queryProcess.outputBuffer = "";
        queryProcess.pendingKey = key;
        queryProcess.command = [
            root.workerBin, "query",
            "--action=" + action,
            "--prompt=" + prompt,
            "--model=" + spec.model,
            "--text=" + text
        ];
        root.uiState = "loading";
        root.focusCard();
        queryProcess.running = true;
    }

    function applyPayload(msg) {
        root.activeAction = msg.action;
        if (msg.state === "error") {
            root.errorText = msg.message;
            root.uiState = "error";
            return;
        }

        if (msg.action === "grammar") {
            if (msg.replacement !== root.grammarText) speakProcess.running = false;
            root.grammarText = msg.replacement;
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
        root.runQuery(root.isGrammar ? "translate" : "grammar", "", "");
    }

    function speak() {
        if (!root.canSpeak) return;
        autoCloseTimer.stop();
        if (speakProcess.running) {
            speakProcess.running = false;
            return;
        }
        root.speechReady = false;
        root.highlightRange = null;
        speakProcess.command = [root.workerBin, "speak", "--text=" + root.replacementText];
        speakProcess.running = true;
    }

    function startEditing() {
        autoCloseTimer.stop();
        root.previousState = root.uiState;
        root.uiState = "editing";
        Qt.callLater(function() { root.focusPromptEditor(root.grammarPrompt); });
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
        root.activeAction = "translate";
        root.sourceText = "";
        root.grammarText = "";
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
            root.workerBin, "stage",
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
                root.ensureDiffRowVisible(root.replacementText.slice(0, ev.start).split("\n").length - 1);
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
