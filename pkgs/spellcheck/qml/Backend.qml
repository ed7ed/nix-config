// Session state machine and worker subprocess orchestration.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "." as Local

Item {
    id: root

    readonly property string workerBin: Quickshell.env("SPELLCHECK_WORKER")
    readonly property var init: JSON.parse(Quickshell.env("SPELLCHECK_SESSION"))

    readonly property var actions: init.actions
    readonly property bool hasInitialText: init.text.length > 0
    readonly property bool speakConfigured: init.canSpeak
    readonly property bool canTranslate: "translate" in actions
    readonly property bool canPaste: init.canPaste

    // States: "input" | "loading" | "preview" | "editing" | "unchanged" | "error"
    property string uiState: hasInitialText ? "loading" : "input"
    property string previousState: "preview"
    property string activeAction: "grammar"
    readonly property string titleText: actions[activeAction].title
    readonly property bool canSpeak: speakConfigured && activeAction !== "translate"
    property string diffMode: Local.Theme.defaultDiffMode
    property string currentPrompt: actions.grammar.prompt
    property string sourceText: init.text
    property string grammarText: ""
    property string replacementText: ""
    property string errorText: ""

    property int lineChangeCount: 0
    property int wordChangeCount: 0
    property var lineDiffRows: []
    property var wordDiffRows: []

    property var queryCache: ({})
    property var lastPrompts: ({})

    readonly property var diffRows: diffMode === "word" ? wordDiffRows : lineDiffRows
    readonly property int changeCount: diffMode === "word" ? wordChangeCount : lineChangeCount

    property bool closing: false
    property bool committing: false

    readonly property bool showExpandedUnchanged:
        uiState === "unchanged" && (speakConfigured || canTranslate)
    readonly property bool isCompact:
        uiState === "loading"
        || uiState === "error"
        || (uiState === "unchanged" && !showExpandedUnchanged)
    readonly property bool isInputting: uiState === "input"
    readonly property bool isEditing: uiState === "editing"
    readonly property bool isTextFocused: isInputting || isEditing
    readonly property bool hasPreviewRows: diffRows.length > 0

    signal focusCard()
    signal focusPromptEditor(string prompt)
    signal resetDiffScroll()

    function cacheKey(action, prompt, text) {
        return action + "\0" + prompt + "\0" + text;
    }

    function promptFor(action) {
        return action in root.lastPrompts ? root.lastPrompts[action] : root.actions[action].prompt;
    }

    function textFor(action) {
        return action === "translate" && root.grammarText ? root.grammarText : root.sourceText;
    }

    function runQuery(targetAction, customPrompt, customText) {
        autoCloseTimer.stop();
        if (customText) {
            root.sourceText = customText;
            root.grammarText = "";
            root.queryCache = ({});
        }

        const action = targetAction || root.activeAction;
        const prompt = customPrompt || root.promptFor(action);
        const text = root.textFor(action);
        root.activeAction = action;
        root.lastPrompts[action] = prompt;

        const key = root.cacheKey(action, prompt, text);
        const cached = root.queryCache[key];
        if (cached) {
            root.applyPayload(cached);
            return;
        }

        queryProcess.outputBuffer = "";
        queryProcess.pendingKey = key;
        queryProcess.command = [
            root.workerBin,
            "query",
            "--action=" + action,
            "--prompt=" + prompt,
            "--text=" + text
        ];
        root.uiState = "loading";
        root.focusCard();
        queryProcess.running = true;
    }

    function applyPayload(msg) {
        root.activeAction = msg.action;
        root.currentPrompt = msg.prompt;

        if (msg.state === "error") {
            root.errorText = msg.message;
            root.uiState = "error";
            return;
        }

        if (msg.action === "grammar") {
            root.grammarText = msg.replacement;
        }
        root.replacementText = msg.replacement;

        if (msg.state === "unchanged") {
            root.lineDiffRows = msg.rows;
            root.wordDiffRows = msg.rows;
            root.uiState = "unchanged";
            if (Local.Theme.autoClose) {
                autoCloseTimer.restart();
            }
        } else {
            root.lineChangeCount = msg.changes_line;
            root.wordChangeCount = msg.changes_word;
            root.lineDiffRows = msg.rows_line;
            root.wordDiffRows = msg.rows_word;
            root.uiState = "preview";
        }
        root.resetDiffScroll();
        Qt.callLater(function() { root.focusCard(); });
    }

    function toggleDiffMode() {
        root.diffMode = root.diffMode === "line" ? "word" : "line";
    }

    function toggleTranslate() {
        if (!root.canTranslate || root.closing || root.committing) return;
        const next = root.activeAction === "translate" ? "grammar" : "translate";
        root.runQuery(next, "", "");
    }

    function speak() {
        if (!root.canSpeak || root.closing || root.committing || speakProcess.running) return;
        autoCloseTimer.stop();
        speakProcess.command = [root.workerBin, "speak", "--text=" + root.replacementText];
        speakProcess.running = true;
    }

    function startEditing() {
        if (root.closing || root.committing || root.uiState === "loading") return;
        autoCloseTimer.stop();
        root.previousState = root.uiState;
        root.uiState = "editing";
        Qt.callLater(function() { root.focusPromptEditor(root.currentPrompt); });
    }

    function cancelEditing() {
        root.uiState = root.previousState;
        Qt.callLater(function() { root.focusCard(); });
    }

    function stage(mode) {
        if (root.closing || root.committing || root.uiState !== "preview") return;
        root.committing = true;
        stageProcess.command = [
            root.workerBin,
            "stage",
            "--replacement=" + root.replacementText,
            "--mode=" + (root.canPaste ? mode : "copy")
        ];
        stageProcess.running = true;
    }

    function quit() {
        if (root.closing || root.committing) return;
        autoCloseTimer.stop();
        if (queryProcess.running) {
            queryProcess.running = false;
        }
        root.closing = true;
        quitTimer.restart();
    }

    Process {
        id: queryProcess
        running: false
        property string outputBuffer: ""
        property string pendingKey: ""

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) { queryProcess.outputBuffer += line + "\n"; }
        }

        onRunningChanged: {
            if (!queryProcess.running && !root.closing && root.uiState === "loading") {
                const msg = JSON.parse(queryProcess.outputBuffer);
                if (msg.state !== "error") {
                    root.queryCache[queryProcess.pendingKey] = msg;
                }
                root.applyPayload(msg);
            }
        }
    }

    Process {
        id: speakProcess
        running: false
    }

    Process {
        id: stageProcess
        running: false

        onRunningChanged: {
            if (!stageProcess.running && root.committing) {
                Qt.quit();
            }
        }
    }

    Timer {
        id: autoCloseTimer
        interval: Local.Theme.autoCloseMs
        repeat: false
        onTriggered: root.quit()
    }

    Timer {
        id: quitTimer
        interval: 190
        repeat: false
        onTriggered: Qt.quit()
    }
}
