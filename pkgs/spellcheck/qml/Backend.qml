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

    readonly property bool hasInitialText: init.hasText
    readonly property bool speakConfigured: init.canSpeak
    readonly property bool canTranslate: init.canTranslate
    readonly property var actionTitles: init.titles

    // States: "input" | "loading" | "preview" | "editing" | "unchanged" | "error"
    property string uiState: hasInitialText ? "loading" : "input"
    property string previousState: "preview"
    property string activeAction: init.action
    property string titleText: init.titles[init.action]
    readonly property bool canSpeak: speakConfigured && activeAction !== "translate"
    property string diffMode: Local.Theme.defaultDiffMode
    property string currentPrompt: init.prompt
    property string replacementText: ""
    property bool canPaste: init.canPaste
    property string errorText: ""

    property int lineChangeCount: 0
    property int wordChangeCount: 0
    property var lineDiffRows: []
    property var wordDiffRows: []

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

    function runQuery(targetAction, customPrompt, customText) {
        autoCloseTimer.stop();
        if (queryProcess.running) {
            queryProcess.running = false;
        }
        const cmd = [root.workerBin, "query"];
        if (targetAction.length > 0) {
            cmd.push("--action", targetAction);
            root.activeAction = targetAction;
            root.titleText = root.actionTitles[targetAction];
        }
        if (customPrompt.length > 0) cmd.push("--prompt", customPrompt);
        if (customText.length > 0) cmd.push("--text", customText);

        queryProcess.outputBuffer = "";
        queryProcess.command = cmd;
        root.uiState = "loading";
        root.focusCard();
        queryProcess.running = true;
    }

    function applyPayload(raw) {
        const msg = JSON.parse(raw);
        root.activeAction = msg.action;
        root.titleText = msg.title;
        root.currentPrompt = msg.prompt;

        if (msg.state === "unchanged") {
            root.replacementText = msg.replacement;
            root.lineDiffRows = msg.rows;
            root.wordDiffRows = msg.rows;
            root.resetDiffScroll();
            root.uiState = "unchanged";
            if (Local.Theme.autoClose) {
                autoCloseTimer.restart();
            }
            root.focusCard();
            return;
        }

        if (msg.state === "preview") {
            root.replacementText = msg.replacement;
            root.canPaste = msg.can_paste;
            root.lineChangeCount = msg.changes_line;
            root.wordChangeCount = msg.changes_word;
            root.lineDiffRows = msg.rows_line;
            root.wordDiffRows = msg.rows_word;
            root.resetDiffScroll();
            root.uiState = "preview";
            root.focusCard();
            return;
        }

        root.errorText = msg.message;
        root.uiState = "error";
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
        speakProcess.command = [root.workerBin, "speak", "--text", root.replacementText];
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
            "--replacement",
            root.replacementText,
            "--mode",
            root.canPaste ? mode : "copy"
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

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) { queryProcess.outputBuffer += line + "\n"; }
        }

        onRunningChanged: {
            if (!queryProcess.running && !root.closing && root.uiState === "loading") {
                root.applyPayload(queryProcess.outputBuffer);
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
