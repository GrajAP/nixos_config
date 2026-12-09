//@ pragma UseQApplication

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import qs

ShellRoot {
  id: root
  function primaryScreenName(): string {
    const screens = Quickshell.screens;
    for (let i = 0; i < screens.length; i++) {
      if (screens[i].name === "DP-1") return screens[i].name;
    }
    return screens.length > 0 ? screens[0].name : "";
  }
  property bool barVisible: true
  property bool launcherVisible: false
  property bool powerVisible: false
  property bool notificationHistoryVisible: false
  property bool keybindHelpVisible: false
  property bool notificationPopupVisible: false
  property string hoverWidgetOpenPage: ""
  property string hoverWidgetButtonPage: ""
  property bool hoverWidgetPanelHovered: false
  property bool hoverWidgetMenuOpen: false
  property var latestNotification: null
  property bool osdVisible: false
  property string osdKind: "volume"
  property real osdValue: 0
  property bool toolStatusVisible: false
  property bool toolBusy: false
  property string toolStatusTitle: ""
  property string toolStatusDetail: ""
  property string screenshotPath: ""
  property bool screenshotOpenAfterCapture: false
  property string pendingScreenshotMode: ""
  property bool pendingScreenshotOpenAfterCapture: false
  property bool screenshotCaptureQueued: false
  property bool screenshotCaptureActive: false
  property var screenshotAnnotations: []
  property var screenshotCurrentStroke: null
  property string screenshotEditMode: "draw"
  property string screenshotTextDraft: ""
  property string screenshotInk: "#ff4d6d"
  property var screenshotInkColors: ["#ff4d6d", "#f59e0b", "#facc15", "#22c55e", "#06b6d4", "#3b82f6", "#a855f7", "#ffffff", "#111827"]
  property int screenshotInkWidth: 5
  property int screenshotTextSize: 32
  property int widgetMotionMs: widgetPage === "clipboard" ? Theme.motionMedium : Theme.motionPanel
  property bool widgetVisible: false
  property bool widgetWindowShown: false
  property string widgetPage: "audio"
  property string weatherForecastMode: "current"
  property string audioTabMode: "devices"
  property string weatherError: ""
  property string weatherLastUpdated: ""
  readonly property bool weatherLoading: weatherQuery.running
  readonly property color secondaryText: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.72)
  readonly property color faintText: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.48)

  // Battery state read straight from sysfs.
  //
  // quickshell 0.3.0 has no battery service: Quickshell.Services.SystemPower
  // does not exist -- importing it makes the whole shell fail to load -- and
  // Services.UPower covers power-profiles, which this fleet leaves to TLP.
  // FileView over sysfs is the supported route, and Io was already imported.
  readonly property string batteryPath:
    batteryProbeBat0.loaded ? batteryProbeBat0.path
    : batteryProbeBat1.loaded ? batteryProbeBat1.path
    : ""
  readonly property bool batteryHasPack: batteryPath !== ""
  readonly property int batteryCapacity: {
    if (!batteryHasPack || !batteryCapacityView.loaded)
      return -1;
    const raw = parseInt(batteryCapacityView.text().trim(), 10);
    return isNaN(raw) ? -1 : raw;
  }
  readonly property bool batteryCharging:
    batteryStatusView.loaded
    && batteryStatusView.text().trim().indexOf("Charging") === 0
  readonly property bool acOnline:
    acOnlineView.loaded && acOnlineView.text().trim() === "1";
  readonly property string batteryStatus:
    batteryStatusView.loaded ? batteryStatusView.text().trim() : "";
  // dell's panel is 864 logical px tall, where the calendar's title bar and date
  // line cost two rows the month grid needs; the desktop keeps both.
  readonly property bool calendarHeader: @calendarHeader@;
  // Small-panel readability mode: true exactly where the header is dropped
  // (dell). The month cells shrink to ~90 px there, so day chips and the
  // "Selected day" rows get a denser layout plus full-text tooltips instead
  // of bare "...". The desktop keeps the current single-line layout.
  readonly property bool calendarCompact: !calendarHeader;
  // TLP pauses charging at its thresholds instead of reporting "Charging".
  readonly property bool batteryPaused: batteryStatus === "Not charging";
  // This pack reports charge_now in uAh and has no energy_now, so watt-hours
  // come from charge_now * voltage_now and the ETA is charge_now / current_now
  // -- the voltage cancels out of both.
  readonly property int batteryChargeNow: batteryReadNumber(batteryChargeNowView)
  readonly property int batteryChargeFull: batteryReadNumber(batteryChargeFullView)
  readonly property int batteryCurrent: Math.abs(batteryReadNumber(batteryCurrentView))
  readonly property int batteryVoltage: batteryReadNumber(batteryVoltageView)
  readonly property real batteryWatts:
    batteryCurrent > 0 && batteryVoltage > 0 ? batteryCurrent * batteryVoltage / 1000000000000 : -1;
  // Percent of the pack per hour: current_now / charge_full is already a
  // fraction per hour, so it only needs the percent factor -- no 3600.
  readonly property real batteryChargeRate:
    batteryCharging && batteryChargeFull > 0
      ? batteryCurrent / batteryChargeFull * 100
      : -1;
  readonly property string batteryTimeRemaining: {
    if (!batteryHasPack)
      return "--";
    if (batteryStatus === "Full" || (acOnline && batteryCapacity >= 100))
      return "full";
    if (batteryPaused)
      return "paused (TLP)";
    if (batteryCurrent <= 0)
      return "--";
    if (batteryCharging)
      return root.formatBatteryHours((batteryChargeFull - batteryChargeNow) / batteryCurrent) + " to full";
    return root.formatBatteryHours(batteryChargeNow / batteryCurrent) + " left";
  }

  // Shared by the bar glyph and BatteryWidget so both read the same.
  readonly property color batteryBarColor: {
    if (!batteryHasPack)
      return Theme.muted;
    if (acOnline)
      return Theme.success;
    if (batteryCapacity < 0)
      return Theme.accent;
    if (batteryCapacity <= 15)
      return Theme.danger;
    if (batteryCapacity <= 30)
      return Theme.warning;
    return Theme.accent;
  }

  // TLP is the fleet's only power daemon, so the profile the widget switches is
  // TLP's AC/BAT mode: "ac" or "bat" forces it, "start" hands the choice back to
  // the power source. tlp-stat prints "<profile>/<mode>".
  property string batteryPowerMode: ""
  readonly property color elevatedSurface: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.92)
  readonly property color hoverSurface: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
  readonly property color translucentPanel: Qt.rgba(Theme.panel.r, Theme.panel.g, Theme.panel.b, 0.97)
  readonly property color textCursorColor: {
    const surfaceLuma = Theme.surface.r * 0.299 + Theme.surface.g * 0.587 + Theme.surface.b * 0.114
    return surfaceLuma < 0.5 ? Theme.text : Theme.background
  }
  readonly property Component themedCursor: Component {
    Rectangle {
      width: 1
      color: root.textCursorColor
    }
  }
  property int shutdownDelayMinutes: 30
  property string shutdownTimerMode: "shutdown"
  readonly property bool breaksEnabled: @breaksEnabled@
  property string shutdownCustomTarget: ""
  property string shutdownPendingTarget: ""
  property int shutdownRemaining: 0
  property string alarmPendingTarget: ""
  property int alarmRemaining: 0
  property bool alarmRinging: false
  property string alarmNameDraft: ""
  property string alarmName: ""
  property int breakWorkMinutes: 30
  property int breakDurationMinutes: 5
  property bool breakAutoRepeat: false
  property string breakPendingTarget: ""
  property int breakRemaining: 0
  property string breakPhase: ""
  readonly property bool breakActive: breakPendingTarget.length > 0 || breakPhase.length > 0
  property string shutdownStatus: ""
  property var codexUsage: null
  property string codexUsageError: ""
  property bool kanataActive: false
  property bool kanataKnown: false
  property bool dndEnabled: false
  readonly property bool cs2Running: {
    const groups = root.workspaceClientsById;
    for (const key in groups) {
      const clients = groups[key];
      if (!Array.isArray(clients)) continue;
      for (const client of clients) {
        if (root.isCs2Client(client)) return true;
      }
    }
    return false;
  }
  readonly property bool notificationsSilenced: root.dndEnabled || root.cs2Running
  readonly property var workspaceEntries: WorkspaceState.entries
  readonly property var workspaceClientsById: WorkspaceState.clientsById
  property var workspaceDragClient: null
  property var workspaceDragTarget: 0
  property var weatherData: null
  property var calendarEvents: []
  property var calendarTaskLists: []
  property var calendarCalendars: []
  property string calendarTab: "today"
  property string calendarQuickDraft: ""
  property string calendarQuickNotice: ""
  readonly property string calendarTool: "@calendarTask@"
  readonly property bool calendarActionRunning: calendarTaskAction.running
  property string calendarError: ""
  property var clipboardEntries: []
  property string clipboardFilter: ""
  property string clipboardStatus: ""
  readonly property bool clipboardLoading: clipboardQuery.running
  property int calendarMonthOffset: 0
  property string calendarSelectedDate: Qt.formatDateTime(clock.date, "yyyy-MM-dd")
  // "yyyy-MM-dd HH:mm", refreshed every 20 s (see calendarNowTick). The agenda
  // "now" line subscribes to this instead of the per-second clock so the list
  // does not rebuild -- and lose its scroll position -- every second.
  property string calendarNowKey: ""
  property string calendarEntryMode: "event"
  property string calendarTitleDraft: ""
  property string overallTodoDraft: ""
  property string overallTodoEditingHref: ""
  property string overallTodoListId: ""
  property string overallTodoListDraft: ""
  property bool overallTodoCreatingList: false
  property string overallTodoSyncNotice: ""
  property bool overallTodoHasDate: false
  property string overallTodoPendingDeleteListId: ""
  property string calendarStartDraft: ""
  property string calendarEndDraft: ""
  property string calendarEditingHref: ""
  property string calendarEditingKind: ""
  property string keybindHelpFilter: ""
  property string keybindHelpSelectedKey: ""
  property bool calendarCanUndo: false
  property bool calendarAllDay: false
  property int calendarEventStartMinutes: 540
  property int calendarEventDurationMinutes: 60
  property string calendarRepeatAction: ""
  property int calendarRepeatDelta: 0
  property bool calendarStale: false
  property string calendarStaleSince: ""
  property string calendarRepeat: "none"
  property string calendarRepeatOriginal: "none"
  property string calendarEditingOccurrence: ""
  property bool calendarEditingRecurring: false
  property bool calendarEditingOverride: false
  property bool calendarDeleteChoice: false
  property bool overallTodoHasStart: false
  property string overallTodoStartDate: ""
  property string overallTodoStartOriginal: ""
  property string overallTodoRepeat: "none"
  property string overallTodoRepeatOriginal: "none"
  // playerctld is a proxy that copies the identity of the last active player:
  // skip it, so the widget always holds the real Spotify.
  readonly property var mediaPlayer: Mpris.players.values.find(player => player.dbusName !== "org.mpris.MediaPlayer2.playerctld" && player.identity.toLowerCase().includes("spotify")) || null
  readonly property var numerals: ["", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
  readonly property var keybindHelpEntries: @keybindHelp@
  readonly property var keyboardMainRows: [
    ["Esc", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12"],
    ["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", "Backspace"],
    ["Tab", "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "[", "]", "\\"],
    ["Caps", "A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "'", "Enter"],
    ["Shift", "Z", "X", "C", "V", "B", "N", "M", ",", ".", "/", "Shift"],
    ["Ctrl", "Mod", "Alt", "Space", "Alt", "Ctrl"]
  ]
  readonly property var keyboardRows: keyboardMainRows
  readonly property var keyboardNavRows: [
    ["Print", "Scroll", "Pause"],
    ["Ins", "Home", "PgUp"],
    ["Del", "End", "PgDn"]
  ]
  readonly property var keyboardArrowRows: [
    ["", "Up", ""],
    ["Left", "Down", "Right"]
  ]
  readonly property var mouseBindKeys: ["Mouse Left", "Mouse Right", "Wheel Up", "Wheel Down"]
  SystemClock { id: clock; precision: SystemClock.Seconds }

  // Battery readers.
  //
  // Power supplies are numbered (BAT0, BAT1...) with no stable symlink, so both
  // are probed and batteryPath keeps whichever one actually loaded. quickshell's
  // FileView exposes no status enum -- only `loaded` -- so that is the gate: on a
  // machine with no pack neither file exists and batteryPath stays "", which hides
  // the whole battery UI (grajpap is a desktop; only the laptops have a pack).
  FileView {
    id: batteryProbeBat0
    path: "/sys/class/power_supply/BAT0/capacity"
    printErrors: false
  }

  FileView {
    id: batteryProbeBat1
    path: "/sys/class/power_supply/BAT1/capacity"
    printErrors: false
  }

  FileView {
    id: batteryCapacityView
    path: root.batteryPath
    printErrors: false
  }

  FileView {
    id: batteryStatusView
    path: root.batteryPath !== ""
      ? root.batteryPath.replace(/\/capacity$/, "/status")
      : ""
    printErrors: false
  }

  FileView {
    id: acOnlineView
    path: "/sys/class/power_supply/AC/online"
    printErrors: false
  }

  FileView {
    id: batteryChargeNowView
    path: root.batterySibling("charge_now")
    printErrors: false
  }

  FileView {
    id: batteryChargeFullView
    path: root.batterySibling("charge_full")
    printErrors: false
  }

  FileView {
    id: batteryCurrentView
    path: root.batterySibling("current_now")
    printErrors: false
  }

  FileView {
    id: batteryVoltageView
    path: root.batterySibling("voltage_now")
    printErrors: false
  }

  // sysfs power_supply attributes do not emit inotify events when their
  // contents change: the kernel notifies the *device* on power_supply_changed,
  // not the attribute file a FileView has open. Without a poll the widget keeps
  // whatever it read at shell start, so plugging the charger in left it saying
  // "On battery" for the rest of the session.
  Timer {
    id: batteryPollTimer
    interval: 5000
    repeat: true
    running: root.batteryHasPack
    onTriggered: {
      batteryCapacityView.reload();
      batteryStatusView.reload();
      acOnlineView.reload();
      batteryChargeNowView.reload();
      batteryChargeFullView.reload();
      batteryCurrentView.reload();
      batteryVoltageView.reload();
    }
  }

  Process {
    id: batteryPowerModeQuery
    command: ["tlp-stat", "-s"]
    stdout: StdioCollector {
      onStreamFinished: {
        const match = /TLP profile\s*=\s*[^/]*\/(\w+)/.exec(text);
        if (match)
          root.batteryPowerMode = match[1].toUpperCase();
      }
    }
  }
  Process {
    id: batteryPowerModeAction
    command: ["sudo", "/run/current-system/sw/bin/tlp", "start"]
    // TLP reapplies asynchronously, so give it a beat before reading the mode back.
    onExited: batteryPowerModeRefresh.restart()
  }
  Timer {
    id: batteryPowerModeRefresh
    interval: 1500
    onTriggered: if (!batteryPowerModeQuery.running) batteryPowerModeQuery.running = true
  }

  GlobalShortcut {
    name: "launcher"
    description: "Toggle application launcher"
    onPressed: {
      root.closeWidget();
      root.keybindHelpVisible = false;
      root.powerVisible = false;
      root.launcherVisible = !root.launcherVisible;
    }
  }
  GlobalShortcut {
    name: "notifications"
    description: "Toggle notification history"
    onPressed: {
      root.closeWidget();
      root.keybindHelpVisible = false;
      root.notificationHistoryVisible = !root.notificationHistoryVisible;
    }
  }
  GlobalShortcut {
    name: "keybindHelp"
    description: "Toggle keybind help"
    onPressed: root.toggleKeybindHelp()
  }
  GlobalShortcut {
    name: "clipboardHistory"
    description: "Toggle clipboard history"
    onPressed: root.toggleClipboardHistory()
  }

  IpcHandler {
    target: "notifications"
    function clear(): void {
      notificationCenter.clear();
      root.notificationHistoryVisible = false;
    }
  }
  IpcHandler {
    target: "widgets"
    function open(page: string): void { root.showHoverWidget(page, false); }
    function close(): void { root.closeWidget(); }
  }
  IpcHandler {
    target: "calendar"
    function toggle(): void { root.toggleWidget("calendar"); }
    function refresh(): void { root.refreshCalendar(); }
    function openTab(tab: string): void {
      root.calendarTab = tab;
      if (!root.widgetVisible || root.widgetPage !== "calendar") root.openWidget("calendar");
    }
  }
  IpcHandler {
    target: "clipboard"
    function clear(): void { root.runClipboardAction("wipe", null); }
    function toggle(): void { root.toggleClipboardHistory(); }
  }
  IpcHandler {
    target: "osd"
    function volume(): void {
      root.osdKind = "volume";
      root.osdValue = Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio ? Math.min(1, Pipewire.defaultAudioSink.audio.volume) : 0;
      root.osdVisible = true; osdTimer.restart();
    }
    function brightness(): void { brightnessQuery.running = true; }
  }
  IpcHandler {
    target: "tools"
    function screenshotEdit(): void { root.captureScreenshot("edit", true); }
    function screenshotCopy(): void { root.captureScreenshot("copy", false); }
    function screenshotSave(): void { root.captureScreenshot("save", false); }
    function voiceStart(): void { root.runTool(["@voiceTool@", "start"], "Voice to text", "Recording… release Pause to transcribe"); }
    function voiceStop(): void { root.runTool(["@voiceTool@", "stop"], "Voice to text", "Transcribing and typing…"); }
  }
  Timer { id: osdTimer; interval: 1200; onTriggered: root.osdVisible = false }
  Timer { id: toolStatusTimer; interval: 1800; onTriggered: root.toolStatusVisible = root.toolBusy }
  Timer {
    id: widgetCloseTimer
    interval: root.widgetMotionMs + 30
    repeat: false
    onTriggered: if (!root.widgetVisible) root.widgetWindowShown = false
  }
  Timer {
    interval: 1000
    running: root.alarmRinging
      || root.alarmPendingTarget.length > 0
      || (root.widgetVisible && root.widgetPage === "shutdown" && root.shutdownPendingTarget.length > 0)
      || root.breakActive
    repeat: true
    onTriggered: root.refreshShutdownStatus()
  }
  Process {
    id: brightnessQuery
    command: ["brightnessctl", "-m"]
    stdout: StdioCollector {
      onStreamFinished: {
        const match = text.match(/,(\d+)%/);
        root.osdKind = "brightness";
        root.osdValue = match ? Number(match[1]) / 100 : 0;
        root.osdVisible = true;
        osdTimer.restart();
      }
    }
  }
  Process {
    id: kanataStatusQuery
    command: ["systemctl", "is-active", "kanata-internalKeyboard.service"]
    stdout: StdioCollector {
      onStreamFinished: {
        const status = text.trim();
        root.kanataActive = status === "active";
        root.kanataKnown = status.length > 0 && status !== "unknown";
      }
    }
  }
  Process {
    id: kanataToggleAction
    command: ["@katanaSwitchTool@"]
    onExited: if (!kanataStatusQuery.running) kanataStatusQuery.running = true
  }
  FileView {
    id: dndStateFile
    path: Quickshell.env("HOME") + "/.cache/quickshell/dnd"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onTextChanged: root.refreshDndState()
    onLoaded: root.refreshDndState()
  }
  Process {
    id: dndToggleAction
    command: ["@dndToggleTool@"]
    onExited: dndStateFile.reload()
  }
  Timer {
    id: dndStateRefresh
    interval: 10000
    running: true
    repeat: true
    onTriggered: dndStateFile.reload()
  }
  Process {
    id: kanataEventMonitor
    command: ["@kanataStatusMonitor@"]
    running: true
    stdout: SplitParser {
      onRead: data => {
        if (data.startsWith("signal ") && !kanataStatusQuery.running)
          kanataStatusQuery.running = true;
      }
    }
    onExited: kanataEventRestart.start()
  }
  Timer {
    id: kanataEventRestart
    interval: 5000
    onTriggered: if (!kanataEventMonitor.running) kanataEventMonitor.running = true
  }
  Process {
    id: codexUsageQuery
    command: ["@codexUsageQuery@"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const payload = JSON.parse(text);
          if (!payload || payload.ok === false) {
            root.codexUsage = null;
            root.codexUsageError = payload && payload.error ? payload.error : "Could not read Codex usage";
            return;
          }
          root.codexUsage = payload;
          root.codexUsageError = "";
        } catch (error) {
          root.codexUsage = null;
          root.codexUsageError = "Could not read Codex usage";
        }
      }
    }
  }
  Process {
    id: weatherQuery
    command: ["@weatherQuery@"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const payload = JSON.parse(text);
          if (payload && payload.error) {
            root.weatherData = null;
            root.weatherError = payload.message || payload.description || "Weather unavailable";
          } else {
            root.weatherData = payload;
            root.weatherError = "";
            root.weatherLastUpdated = Qt.formatDateTime(clock.date, "HH:mm");
          }
        } catch (error) {
          root.weatherData = null;
          root.weatherError = "Could not read weather data";
        }
      }
    }
  }
  Process {
    id: calendarQuery
    command: ["@calendarQuery@"]
    property bool refreshQueued: false
    stdout: StdioCollector {
      onStreamFinished: {
        // A query can end before it printed anything (aborted, crashed, or
        // still warming up). Keep the last good data instead of blanking the
        // widget and claiming the calendar could not be read.
        if (text.trim().length === 0)
          return;
        try {
          const payload = JSON.parse(text);
          root.calendarEvents = payload.events || [];
          root.calendarTaskLists = root.sortedCalendarTaskLists(payload.taskLists || []);
          root.calendarCalendars = payload.calendars || [];
          root.calendarCanUndo = Boolean(payload.canUndo);
          const selectedListStillExists = root.calendarTaskLists.some(list => list.id === root.overallTodoListId);
          if (root.overallTodoListId.length > 0 && root.overallTodoListId !== "*" && !selectedListStillExists)
            root.overallTodoListId = "";
          if (root.overallTodoListId.length === 0 && root.calendarTaskLists.length > 0)
            root.overallTodoListId = root.calendarTaskLists[0].id;
          root.calendarError = payload.error || "";
          root.calendarStale = Boolean(payload.stale);
          root.calendarStaleSince = payload.staleSince || "";
        } catch (error) {
          root.calendarError = "Could not read calendar data";
        }
      }
    }
    onExited: {
      if (calendarQuery.refreshQueued) {
        calendarQuery.refreshQueued = false;
        calendarQuery.running = true;
      }
    }
  }
  Process {
    id: calendarTaskAction
    property bool succeeded: false
    property string actionName: ""
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const payload = JSON.parse(text);
          calendarTaskAction.succeeded = payload.ok !== false;
          root.calendarError = payload.error || "";
          if (calendarTaskAction.succeeded) {
            if (payload.undoable !== undefined)
              root.calendarCanUndo = Boolean(payload.undoable);
            if (calendarTaskAction.actionName === "add-overall-task" || calendarTaskAction.actionName === "edit-overall-task")
              root.resetOverallTodoEditor();
            if (calendarTaskAction.actionName === "add") {
              root.calendarQuickNotice = payload.preview || "";
              root.calendarQuickDraft = "";
            }
            if (calendarTaskAction.actionName === "create-task-list") {
              root.overallTodoListDraft = "";
              root.overallTodoCreatingList = false;
              root.overallTodoListId = payload.taskListId || "";
              if (payload.requiresDavxActivation) {
                const listName = payload.taskListName || "New list";
                root.overallTodoSyncNotice = "List \"" + listName + "\" is on the server. Phone: DAVx⁵ > grajpap > Refresh list > enable it > Synchronise now.";
              }
            }
            if (calendarTaskAction.actionName === "delete-task-list") {
              root.overallTodoListId = "";
              root.overallTodoPendingDeleteListId = "";
            }
            if (calendarTaskAction.actionName === "undo")
              root.resetOverallTodoEditor();
          }
        } catch (error) {
          calendarTaskAction.succeeded = false;
          root.calendarError = "Calendar action returned invalid data";
        }
      }
    }
    onExited: {
      if (calendarTaskAction.succeeded) root.resetCalendarEditor();
      calendarTaskAction.succeeded = false;
      calendarTaskAction.actionName = "";
      root.refreshCalendar();
    }
  }
  Process {
    id: clipboardQuery
    command: ["@clipboardTool@", "list"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          root.clipboardEntries = JSON.parse(text);
          root.clipboardStatus = root.clipboardEntries.length > 0 ? "" : "Clipboard history is empty";
        } catch (error) {
          root.clipboardEntries = [];
          root.clipboardStatus = "Could not read clipboard history";
        }
      }
    }
  }
  Process {
    id: clipboardAction
    onExited: clipboardQuery.running = true
  }
  Process {
    id: screenshotAction
    stdout: StdioCollector {
      onStreamFinished: {
        const lines = text.trim().split("\n").filter(line => line.length > 0);
        const path = lines.length > 0 ? lines[lines.length - 1] : "";
        if (path.length > 0) {
          if (root.screenshotPath === path)
            root.screenshotPath = "";
          root.screenshotPath = path;
          root.screenshotAnnotations = [];
          root.screenshotCurrentStroke = null;
          if (root.screenshotOpenAfterCapture) root.openWidget("screenshot");
        }
      }
    }
    onExited: {
      root.toolBusy = false;
      toolStatusTimer.restart();
      if (root.screenshotCaptureQueued) {
        root.startScreenshotCapture(root.pendingScreenshotMode, root.pendingScreenshotOpenAfterCapture);
      } else {
        root.screenshotOpenAfterCapture = false;
        root.screenshotCaptureActive = false;
      }
    }
  }
  Process {
    id: shutdownTimerAction
    stdout: StdioCollector {
      onStreamFinished: root.applyShutdownStatus(text)
    }
  }
  Component.onCompleted: {
    kanataStatusQuery.running = true;
    weatherQuery.running = true;
    calendarQuery.running = true;
    codexUsageQuery.running = true;
    root.calendarNowKey = Qt.formatDateTime(clock.date, "yyyy-MM-dd HH:mm");
    root.refreshShutdownStatus();
  }
  Timer {
    interval: 15 * 60 * 1000
    running: true
    repeat: true
    onTriggered: weatherQuery.running = true
  }
  Timer {
    interval: 5 * 60 * 1000
    running: true
    repeat: true
    onTriggered: root.refreshCalendar()
  }
  Timer {
    id: calendarTimeRepeatTimer
    interval: 115
    repeat: true
    onTriggered: root.adjustCalendarTime(root.calendarRepeatAction, root.calendarRepeatDelta)
  }
  Timer {
    id: calendarNowTick
    interval: 5000
    running: true
    repeat: true
    onTriggered: root.calendarNowKey = Qt.formatDateTime(clock.date, "yyyy-MM-dd HH:mm")
  }
  Timer {
    id: codexUsageTimer
    interval: 4 * 60 * 1000
    running: true
    repeat: true
    onTriggered: if (!codexUsageQuery.running) codexUsageQuery.running = true
  }
  Timer {
    id: hoverWidgetCloseTimer
    interval: 220
    repeat: false
    onTriggered: {
      if (root.screenshotCaptureActive) return;
      if (root.hoverWidgetOpenPage.length === 0) return;
      if (!root.widgetVisible || root.widgetPage !== root.hoverWidgetOpenPage) {
        root.hoverWidgetOpenPage = "";
        return;
      }
      if (root.hoverWidgetButtonPage !== root.hoverWidgetOpenPage && !root.hoverWidgetPanelHovered && !root.hoverWidgetMenuOpen) {
        root.closeWidget();
        root.hoverWidgetOpenPage = "";
      }
    }
  }
  function openWidget(page) {
    widgetCloseTimer.stop();
    root.keybindHelpVisible = false;
    root.launcherVisible = false;
    root.powerVisible = false;
    root.notificationHistoryVisible = false;
    widgetWindowShown = true;
    widgetPage = page;
    widgetVisible = true;
    if (page === "weather") weatherQuery.running = true;
    if (page === "calendar") root.refreshCalendar();
    if (page === "clipboard") clipboardQuery.running = true;
    if (page === "shutdown") {
      if (root.breakActive)
        root.shutdownTimerMode = "break";
      else if (root.alarmRinging || root.alarmPendingTarget.length > 0)
        root.shutdownTimerMode = "alarm";
      root.refreshShutdownStatus();
    }
  }
  function toggleClipboardHistory() {
    root.toggleWidget("clipboard");
  }
  function refreshClipboard() {
    if (!clipboardQuery.running) clipboardQuery.running = true;
  }
  function refreshWeather() {
    if (!weatherQuery.running) weatherQuery.running = true;
  }
  function displayTrayMenu(item, anchorItem, x, y) {
    if (!item || !item.hasMenu) return;
    const point = anchorItem.mapToItem(widgetWindow.contentItem, x, y);
    item.display(widgetWindow, point.x, point.y);
  }
  function closeWidget() {
    hoverWidgetCloseTimer.stop();
    root.hoverWidgetOpenPage = "";
    root.hoverWidgetButtonPage = "";
    root.hoverWidgetPanelHovered = false;
    root.hoverWidgetMenuOpen = false;
    widgetVisible = false;
    widgetCloseTimer.restart();
  }
  function toggleWidget(page) {
    if (widgetVisible && widgetPage === page) {
      closeWidget();
      return;
    }
    openWidget(page);
  }
  function showHoverWidget(page, fromHover) {
    if (fromHover !== false && (root.keybindHelpVisible || (root.widgetVisible && root.widgetPage === "calendar" && root.widgetPage !== page)))
      return;
    hoverWidgetCloseTimer.stop();
    root.hoverWidgetOpenPage = page;
    root.hoverWidgetButtonPage = page;
    if (root.widgetVisible && root.widgetPage === page) return;
    root.openWidget(page);
    if (page === "codex" && !codexUsageQuery.running)
      codexUsageQuery.running = true;
  }
  function leaveHoverWidgetButton(page) {
    if (root.hoverWidgetButtonPage === page)
      root.hoverWidgetButtonPage = "";
    root.scheduleHoverWidgetClose(page);
  }
  function scheduleHoverWidgetClose(page) {
    if (root.screenshotCaptureActive) return;
    if (root.hoverWidgetOpenPage === page && root.widgetVisible && root.widgetPage === page && !root.hoverWidgetMenuOpen)
      hoverWidgetCloseTimer.restart();
  }
  function setHoverWidgetMenuOpen(open) {
    root.hoverWidgetMenuOpen = open;
    if (open)
      hoverWidgetCloseTimer.stop();
    else
      root.scheduleHoverWidgetClose(root.widgetPage);
  }
  function toggleKeybindHelp() {
    const nextVisible = !root.keybindHelpVisible;
    root.closeWidget();
    root.widgetWindowShown = false;
    root.launcherVisible = false;
    root.powerVisible = false;
    root.notificationHistoryVisible = false;
    root.keybindHelpVisible = nextVisible;
    if (nextVisible) {
      root.keybindHelpFilter = "";
      root.keybindHelpSelectedKey = "";
    }
  }
  function toggleCodexUsage() {
    root.toggleWidget("codex");
    codexUsageQuery.running = true;
  }
  function barWidgetActive(page) {
    return root.widgetVisible && root.widgetPage === page;
  }
  function barWidgetBackground(page) {
    return root.barWidgetActive(page) ? Theme.accentSoft : "transparent";
  }
  function barWidgetBorder(page) {
    return "transparent";
  }
  function barWidgetText(page, inactiveColor) {
    return root.barWidgetActive(page) ? Theme.accent : inactiveColor;
  }
  function isT3CodeClient(client) {
    const className = String((client && client.className) || "").toLowerCase();
    const title = String((client && client.title) || "").toLowerCase();
    return className.includes("t3code") || title.includes("t3code") || title.includes("t3 code");
  }
  function isCs2Client(client) {
    const className = String((client && client.className) || "").toLowerCase();
    const title = String((client && client.title) || "").toLowerCase();
    return className === "cs2" || className.startsWith("cs2:") || title.includes("counter-strike");
  }
  function refreshDndState() {
    root.dndEnabled = dndStateFile.loaded && dndStateFile.text().trim() === "1";
  }
  function appIconForClient(client) {
    const value = String((client && (client.className || client.title)) || "").toLowerCase();
    if (root.isCs2Client(client)) return "";
    if (value.includes("firefox")) return "󰈹";
    if (value.includes("chromium") || value.includes("chrome") || value.includes("brave")) return "";
    if (value.includes("helium")) return "";
    if (value.includes("spotify")) return "";
    if (value.includes("discord") || value.includes("vesktop")) return "󰙯";
    if (value.includes("signal")) return "󰭹";
    if (value.includes("obsidian")) return "󰠮";
    if (root.isT3CodeClient(client) || value.includes("cursor") || value.includes("code") || value.includes("codium")) return "󰨞";
    if (value.includes("kitty") || value.includes("wezterm") || value.includes("alacritty") || value.includes("foot")) return "";
    if (value.includes("steam")) return "";
    if (value.includes("obs")) return "󰻂";
    if (value.includes("ferdium")) return "󰭻";
    if (value.includes("org.gnome.nautilus") || value.includes("dolphin") || value.includes("nemo")) return "󰉋";
    return "󰘔";
  }
  function appThemeIconForClient(client) {
    const value = String((client && (client.className || client.title)) || "").toLowerCase();
    if (root.isCs2Client(client)) return "steam_icon_730";
    if (value.includes("firefox")) return "firefox";
    if (value.includes("chromium")) return "chromium";
    if (value.includes("chrome")) return "google-chrome";
    if (value.includes("brave")) return "brave-browser";
    if (value.includes("helium")) return "helium";
    if (value.includes("spotify")) return "spotify";
    if (value.includes("vesktop") || value.includes("discord")) return "discord";
    if (value.includes("signal")) return "signal-desktop";
    if (value.includes("obsidian")) return "obsidian";
    if (root.isT3CodeClient(client)) return "t3code";
    if (value.includes("cursor")) return "cursor";
    if (value.includes("codium")) return "vscodium";
    if (value.includes("code")) return "visual-studio-code";
    if (value.includes("kitty")) return "kitty";
    if (value.includes("wezterm")) return "org.wezfurlong.wezterm";
    if (value.includes("alacritty")) return "Alacritty";
    if (value.includes("foot")) return "foot";
    if (value.includes("steam")) return "steam";
    if (value.includes("obs")) return "com.obsproject.Studio";
    if (value.includes("ferdium")) return "ferdium";
    if (value.includes("dolphin")) return "system-file-manager";
    if (value.includes("org.gnome.nautilus")) return "org.gnome.Nautilus";
    if (value.includes("nemo")) return "nemo";
    return "application-x-executable";
  }
  function appIconSourceForClient(client) {
    return Quickshell.iconPath(root.appThemeIconForClient(client), "application-x-executable");
  }
  function appIconSizeForClient(client, normalSize) {
    const value = String((client && (client.className || client.title)) || "").toLowerCase();
    if (value.includes("helium")) return Math.max(16, normalSize - 3);
    return normalSize;
  }
  function appColorForClient(client) {
    const value = String((client && (client.className || client.title)) || "").toLowerCase();
    if (root.isCs2Client(client)) return "#f59e0b";
    if (value.includes("firefox")) return "#f97316";
    if (value.includes("chromium") || value.includes("chrome") || value.includes("brave") || value.includes("helium")) return "#60a5fa";
    if (value.includes("spotify")) return "#22c55e";
    if (value.includes("discord") || value.includes("vesktop")) return "#8b5cf6";
    if (value.includes("signal")) return "#38bdf8";
    if (value.includes("obsidian")) return "#a78bfa";
    if (root.isT3CodeClient(client) || value.includes("cursor") || value.includes("code") || value.includes("codium")) return "#3b82f6";
    if (value.includes("kitty") || value.includes("wezterm") || value.includes("alacritty") || value.includes("foot")) return "#64748b";
    if (value.includes("steam")) return "#1d4ed8";
    if (value.includes("obs")) return "#7c3aed";
    if (value.includes("ferdium")) return "#f59e0b";
    if (value.includes("org.gnome.nautilus") || value.includes("dolphin") || value.includes("nemo")) return "#06b6d4";
    return Theme.surfaceAlt;
  }
  function workspaceClientList(workspaceId, limit) {
    return (root.workspaceClientsById[String(workspaceId)] || []).slice(0, limit);
  }
  function workspaceClientIcons(workspaceId, limit) {
    const clients = root.workspaceClientsById[String(workspaceId)] || [];
    const icons = [];
    for (const client of clients) {
      const icon = root.appIconForClient(client);
      if (!icons.includes(icon)) icons.push(icon);
      if (icons.length >= limit) break;
    }
    return icons;
  }
  function workspaceIds() {
    return root.workspaceEntries.map(workspace => workspace.id);
  }
  function workspaceEntryById(workspaceId) {
    const key = String(workspaceId);
    for (const workspace of root.workspaceEntries) {
      if (String(workspace.id) === key)
        return workspace;
    }
    return null;
  }
  function workspaceDispatchName(workspaceId) {
    const workspace = root.workspaceEntryById(workspaceId);
    return workspace && workspace.name ? String(workspace.name) : String(workspaceId);
  }
  // In lua mode `hyprctl dispatch` evaluates its argument as a Lua
  // expression, so legacy "workspace N" syntax fails. Emit a typed call.
  function luaWorkspaceRef(name) {
    const text = String(name);
    return (/^-?\d+$/.test(text) ? text : "\"" + text + "\"");
  }
  function workspaceIsSpecial(workspaceId) {
    return root.workspaceDispatchName(workspaceId).indexOf("special:") === 0;
  }
  function specialWorkspaceName(workspaceId) {
    const name = root.workspaceDispatchName(workspaceId);
    return name.indexOf("special:") === 0 ? name.slice(8) : name;
  }
  function openWorkspace(workspaceId) {
    root.closeTransientPanels();
    root.clearWorkspaceInteraction();
    if (root.workspaceIsSpecial(workspaceId))
      Quickshell.execDetached(["toggle-special-workspace", root.specialWorkspaceName(workspaceId)]);
    else
      Hyprland.dispatch("hl.dsp.focus({ workspace = " + root.luaWorkspaceRef(root.workspaceDispatchName(workspaceId)) + " })");
  }
  function workspaceDisplayName(workspaceId) {
    const name = root.workspaceDispatchName(workspaceId);
    return name.indexOf("special:") === 0 ? name.slice(8) : name;
  }
  function workspaceCellHeight(workspaceId) {
    const clients = root.workspaceClientsById[String(workspaceId)] || [];
    if (clients.length === 0) return 34;
    return Math.min(220, 24 + Math.min(clients.length, 5) * 30 + (clients.length > 5 ? 26 : 0));
  }
  function workspaceIdAtY(y) {
    const workspaces = root.workspaceEntries;
    const spacing = 7;
    let top = 0;
    for (const workspace of workspaces) {
      const cellHeight = root.workspaceCellHeight(workspace.id);
      if (y >= top && y <= top + cellHeight)
        return workspace.id;
      top += cellHeight + spacing;
    }
    return 0;
  }
  function clearWorkspaceInteraction() {
    root.workspaceDragClient = null;
    root.workspaceDragTarget = 0;
  }
  function moveWorkspaceClient(client, workspaceId) {
    if (!client || !client.address || workspaceId === 0 || client.workspaceId === workspaceId) {
      root.clearWorkspaceInteraction();
      return;
    }
    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.move({ workspace = " + root.luaWorkspaceRef(root.workspaceDispatchName(workspaceId)) + ", follow = false, window = \"address:" + client.address + "\" })"]);
    if (root.workspaceIsSpecial(workspaceId))
      Quickshell.execDetached(["sync-special-workspaces-monitor"]);
    root.clearWorkspaceInteraction();
    WorkspaceState.scheduleRefresh();
  }
  function refreshCodexUsage() {
    if (!codexUsageQuery.running) codexUsageQuery.running = true;
  }
  function closeTransientPanels() {
    root.closeWidget();
    root.launcherVisible = false;
    root.powerVisible = false;
    root.notificationHistoryVisible = false;
    root.keybindHelpVisible = false;
  }
  function keybindHelpCategories() {
    const categories = [];
    for (const entry of root.keybindHelpEntries) {
      if (!categories.includes(entry.category))
        categories.push(entry.category);
    }
    return categories;
  }
  function keybindsInCategory(category) {
    return root.keybindHelpEntries.filter(entry => entry.category === category);
  }
  function keybindMatchesKey(entry, key) {
    if (!entry || !entry.combo || !key) return false;
    const combo = String(entry.combo).toUpperCase();
    const label = String(key).toUpperCase();
    if (label === "MOD") return combo.includes("MOD");
    if (label === "CTRL") return combo.includes("CTRL");
    if (label === "ALT") return combo.includes("ALT") || combo.includes("MOD");
    if (label === "SHIFT") return combo.includes("SHIFT");
    if (label === "SPACE") return combo.includes("SPACE");
    if (label === "ENTER") return combo.includes("ENTER");
    if (label === "PRINT") return combo.includes("PRINT");
    if (label === "PAUSE") return combo.includes("PAUSE");
    if (label === "MOUSE LEFT" || label === "MOUSE RIGHT" || label === "WHEEL UP" || label === "WHEEL DOWN")
      return combo.includes(label);
    return combo.split(",").map(part => part.trim().toUpperCase()).includes(label);
  }
  function keybindsForKey(key) {
    return root.keybindHelpEntries.filter(entry => root.keybindMatchesKey(entry, key));
  }
  function filteredKeybindHelpEntries() {
    const query = root.keybindHelpFilter.trim().toLowerCase();
    if (query.length === 0) return root.keybindHelpEntries;
    return root.keybindHelpEntries.filter(entry =>
      String(entry.combo || "").toLowerCase().includes(query) ||
      String(entry.description || "").toLowerCase().includes(query) ||
      String(entry.category || "").toLowerCase().includes(query));
  }
  function keybindHelpFilteredCategories() {
    const categories = [];
    for (const entry of root.filteredKeybindHelpEntries()) {
      if (!categories.includes(entry.category))
        categories.push(entry.category);
    }
    return categories;
  }
  function batteryReadNumber(view) {
    if (!view.loaded)
      return -1;
    const value = parseInt(view.text().trim(), 10);
    return isNaN(value) ? -1 : value;
  }
  function batterySibling(name) {
    return root.batteryPath !== "" ? root.batteryPath.replace(/\/capacity$/, "/" + name) : "";
  }
  function formatBatteryHours(hours) {
    if (!isFinite(hours) || hours <= 0)
      return "--";
    const minutes = Math.round(hours * 60);
    if (minutes < 60)
      return minutes + "m";
    const whole = Math.floor(minutes / 60);
    const rest = minutes % 60;
    return rest === 0 ? whole + "h" : whole + "h " + rest + "m";
  }
  function refreshBatteryPowerMode() {
    if (!batteryPowerModeQuery.running)
      batteryPowerModeQuery.running = true;
  }
  function setBatteryPowerMode(mode) {
    if (batteryPowerModeAction.running)
      return;
    batteryPowerModeAction.command = ["sudo", "/run/current-system/sw/bin/tlp", mode];
    batteryPowerModeAction.running = true;
  }
  function batteryPowerModeText() {
    if (!batteryHasPack)
      return "No pack";
    if (batteryPowerMode === "BAT" && acOnline)
      return "Battery saver (forced)";
    if (batteryPowerMode === "AC" && !acOnline)
      return "Performance (forced)";
    if (batteryPowerMode === "BAT")
      return "Battery saver (TLP)";
    if (batteryPowerMode === "AC")
      return "Performance (TLP)";
    return "reading TLP…";
  }
  function batteryPowerModeSelected(mode) {
    if (mode === "auto")
      return (acOnline && batteryPowerMode === "AC") || (!acOnline && batteryPowerMode === "BAT");
    return batteryPowerMode === mode.toUpperCase();
  }
  function filteredKeybindsInCategory(category) {
    return root.filteredKeybindHelpEntries().filter(entry => entry.category === category);
  }
  function selectedKeybinds() {
    if (root.keybindHelpSelectedKey.length === 0) return [];
    return root.keybindsForKey(root.keybindHelpSelectedKey);
  }
  function keybindKeyLabel(key) {
    const matches = root.keybindsForKey(key);
    if (matches.length === 0) return "";
    if (matches.length === 1) return matches[0].description;
    return matches.length + " binds";
  }
  function keyWidthUnits(key) {
    if (key === "") return 1;
    if (key === "Space") return 5.4;
    if (key === "Backspace") return 1.7;
    if (key === "Tab" || key === "Caps" || key === "Enter") return 1.45;
    if (key === "Shift") return 1.75;
    if (key === "Mouse Left" || key === "Mouse Right" || key === "Wheel Up" || key === "Wheel Down") return 1.8;
    return 1;
  }
  function isSmallWidget(page) {
    return page === "audio" || page === "media" || page === "weather" || page === "codex" || page === "shutdown" || page === "tray" || page === "battery";
  }
  function widgetPreferredWidth() {
    if (widgetPage === "screenshot") return 940;
    if (widgetPage === "calendar") return Math.min(widgetWindow.width, 1240);
    if (widgetPage === "clipboard") return 560;
    if (widgetPage === "tools") return 340;
    if (root.isSmallWidget(widgetPage)) return 430;
    return 420;
  }
  function widgetPreferredHeight() {
    if (widgetPage === "screenshot") return 860;
    if (widgetPage === "calendar") return widgetWindow.height;
    if (widgetPage === "clipboard") return widgetWindow.height;
    if (widgetPage === "tools") return 340;
    if (root.isSmallWidget(widgetPage)) return 500;
    return 620;
  }
  function audioNodeLabel(node) {
    return node ? (node.description || node.nickname || node.name || "Unknown device") : "No device";
  }
  function audioSinks() {
    const sinks = Pipewire.nodes.values.filter(node => node.audio && node.isSink && !node.isStream);
    if (sinks.length === 0 && Pipewire.defaultAudioSink) return [Pipewire.defaultAudioSink];
    return sinks;
  }
  function audioSources() {
    const sources = Pipewire.nodes.values.filter(node => node.audio && !node.isSink && !node.isStream);
    if (sources.length === 0 && Pipewire.defaultAudioSource) return [Pipewire.defaultAudioSource];
    return sources;
  }
  function selectAudioSink(node) {
    if (node) Pipewire.preferredDefaultAudioSink = node;
  }
  function selectAudioSource(node) {
    if (node) Pipewire.preferredDefaultAudioSource = node;
  }
  function runTool(command, title, detail) {
    root.toolBusy = true;
    root.toolStatusVisible = true;
    root.toolStatusTitle = title;
    root.toolStatusDetail = detail;
    toolStatusTimer.stop();
    Quickshell.execDetached(command);
    root.toolBusy = false;
    toolStatusTimer.restart();
  }
  function runWidgetTool(command, title, detail) {
    root.closeWidget();
    Qt.callLater(() => root.runTool(command, title, detail));
  }
  function runScreenshotEditedTool(action, title, detail) {
    if (root.screenshotPath.length === 0) return;
    root.runWidgetTool(root.screenshotEditedArgs(action), title, detail);
  }
  function saveEditedScreenshot() {
    root.runScreenshotEditedTool("save-edited", "Screenshot", "Saved edited image");
  }
  function copyEditedScreenshot() {
    root.runScreenshotEditedTool("copy-edited", "Screenshot", "Copied edited image");
  }
  function captureScreenshot(mode, openAfter) {
    root.screenshotPath = "";
    root.screenshotAnnotations = [];
    root.screenshotCurrentStroke = null;
    root.pendingScreenshotMode = mode;
    root.pendingScreenshotOpenAfterCapture = openAfter;
    root.screenshotCaptureQueued = true;
    root.screenshotCaptureActive = true;
    root.toolBusy = true;
    root.toolStatusVisible = false;
    root.toolStatusTitle = "Screenshot";
    root.toolStatusDetail = mode === "edit" ? "Select an area for preview" : "Select an area to save";
    toolStatusTimer.stop();
    hoverWidgetCloseTimer.stop();
    if (screenshotAction.running) {
      screenshotAction.running = false;
    } else {
      root.startScreenshotCapture(mode, openAfter);
    }
  }
  function startScreenshotCapture(mode, openAfter) {
    root.screenshotOpenAfterCapture = openAfter;
    root.screenshotCaptureQueued = false;
    root.screenshotCaptureActive = true;
    screenshotAction.exec(["@screenshotTool@", mode]);
  }
  function screenshotEditedArgs(action) {
    return ["@screenshotTool@", action, root.screenshotPath, JSON.stringify(root.screenshotAnnotations)];
  }
  function pad2(value) {
    const text = String(Math.max(0, Math.min(99, Math.round(value))));
    return text.length < 2 ? "0" + text : text;
  }
  function codexUsageValue(key) {
    if (!root.codexUsage) return null;
    const rawValue = root.codexUsage[key];
    if (rawValue === null || rawValue === undefined || rawValue === "") return null;
    const value = Number(rawValue);
    return Number.isFinite(value) ? value : null;
  }
  function codexUsagePercent(key) {
    const value = root.codexUsageValue(key);
    return value === null ? 0 : Math.max(0, Math.min(100, value));
  }
  function codexUsageBarColor(key) {
    const value = root.codexUsageValue(key);
    if (value === null) return Theme.muted;
    if (value >= 90) return Theme.danger;
    if (value >= 75) return Theme.warning;
    return Theme.accent;
  }
  function codexUsageMetricText(key) {
    if (root.codexUsageError.length > 0) return "!";
    const value = root.codexUsageValue(key);
    return value === null ? "--" : Math.round(value) + "%";
  }
  function codexUsageRemainingPercent(value) {
    const used = Number(value);
    if (!Number.isFinite(used)) return null;
    const remaining = 100 - used;
    if (!Number.isFinite(remaining)) return null;
    return Math.max(0, Math.min(100, Math.round(remaining)));
  }
  function codexUsageSummaryText() {
    if (root.codexUsageError.length > 0) return "!";
    const codexUsed = root.codexUsageValue("codexPrimaryUsedPercent");
    const sparkUsed = root.codexUsageValue("sparkPrimaryUsedPercent");
    if (codexUsed === null && sparkUsed === null) return "-";
    if (codexUsed === null) return ", / " + Math.round(sparkUsed) + "%";
    if (sparkUsed === null) return Math.round(codexUsed) + "% /, ";
    return Math.round(codexUsed) + "% / " + Math.round(sparkUsed) + "%";
  }
  function codexUsageResetLabel(expiresAt) {
    const target = Number(expiresAt);
    if (!Number.isFinite(target) || target <= 0) return "-";
    const seconds = Math.floor(target - Date.now() / 1000);
    if (seconds <= 0) return "now";
    const days = Math.floor(seconds / 86400);
    const hours = Math.floor((seconds % 86400) / 3600);
    const minutes = Math.max(1, Math.floor((seconds % 3600) / 60));
    const clockText = Qt.formatDateTime(new Date(target * 1000), "HH:mm");
    if (days > 0) return days + "d " + hours + "h (" + clockText + ")";
    if (hours > 0) return hours + "h " + minutes + "m (" + clockText + ")";
    return minutes + "m (" + clockText + ")";
  }
  function codexUsageTooltipText() {
    if (root.codexUsageError.length > 0)
      return "Codex usage: " + root.codexUsageError;
    if (!root.codexUsage) return "Codex usage unavailable";
    const planType = root.codexUsage.planType || "unknown";
    const codexUsed = root.codexUsageValue("codexPrimaryUsedPercent");
    const sparkUsed = root.codexUsageValue("sparkPrimaryUsedPercent");
    const codexReset = root.codexUsageResetLabel(root.codexUsageValue("codexPrimaryResetsAt"));
    const sparkReset = root.codexUsageResetLabel(root.codexUsageValue("sparkPrimaryResetsAt"));
    const codexWindow = root.codexUsageWindowLabel(root.codexUsageValue("codexPrimaryWindowMinutes"));
    const sparkWindow = root.codexUsageWindowLabel(root.codexUsageValue("sparkPrimaryWindowMinutes"));
    return "Codex usage (" + planType + ")\n" +
      "Codex: " + (codexUsed === null ? "-" : Math.round(codexUsed) + "% used, reset " + codexReset) + " (" + codexWindow + ")\n" +
      "Spark: " + (sparkUsed === null ? "-" : Math.round(sparkUsed) + "% used, reset " + sparkReset) + " (" + sparkWindow + ")";
  }
  function codexUsageWindowLabel(minutesValue) {
    const minutes = Number(minutesValue);
    if (!Number.isFinite(minutes)) return "-";
    const days = Math.floor(minutes / 1440);
    const hours = Math.floor((minutes % 1440) / 60);
    const rest = Math.round(minutes % 60);
    if (days > 0) return days + "d " + hours + "h";
    if (hours > 0) return hours + "h " + rest + "m";
    return rest + "m";
  }
  function setShutdownDelay(minutes) {
    root.shutdownDelayMinutes = Math.max(1, Math.min(1440, Math.round(minutes)));
  }
  function shutdownDelayLabel() {
    const minutes = root.shutdownDelayMinutes;
    if (minutes < 60) return minutes + " min";
    const hours = Math.floor(minutes / 60);
    const rest = minutes % 60;
    return rest === 0 ? hours + " h" : hours + " h " + rest + " min";
  }
  function setBreakWorkDelay(minutes) {
    root.breakWorkMinutes = Math.max(5, Math.min(720, Math.round(minutes)));
  }
  function breakWorkDelayLabel() {
    const minutes = root.breakWorkMinutes;
    if (minutes < 60) return minutes + " min";
    const hours = Math.floor(minutes / 60);
    const rest = minutes % 60;
    return rest === 0 ? hours + " h" : hours + " h " + rest + " min";
  }
  function formatPendingTarget(target) {
    if (!target) return "";
    const match = target.match(/^in\s+(\d+)\s+min$/);
    if (match) {
      const totalMin = Number(match[1]);
      if (totalMin >= 60) {
        const h = Math.floor(totalMin / 60);
        const m = totalMin % 60;
        return m === 0 ? "in " + h + " h" : "in " + h + " h " + m + " min";
      }
    }
    return target;
  }
  function shutdownRemainingLabel() {
    return root.timerRemainingLabel(root.shutdownRemaining);
  }
  function timerRemainingLabel(value) {
    const seconds = Math.max(0, Number(value) || 0);
    const hours = Math.floor(seconds / 3600);
    const minutes = Math.floor((seconds % 3600) / 60);
    const rest = seconds % 60;
    if (hours > 0)
      return root.pad2(hours) + ":" + root.pad2(minutes) + ":" + root.pad2(rest);
    return root.pad2(minutes) + ":" + root.pad2(rest);
  }
  function applyShutdownStatus(text) {
    try {
      const payload = JSON.parse(text.trim());
      root.shutdownCustomTarget = payload.custom || "";
      root.shutdownPendingTarget = root.formatPendingTarget(payload.pending || "");
      root.shutdownRemaining = Number(payload.remaining || 0);
      root.alarmPendingTarget = root.formatPendingTarget(payload.alarmPending || "");
      root.alarmRemaining = Number(payload.alarmRemaining || 0);
      const wasRinging = root.alarmRinging;
      root.alarmRinging = Boolean(payload.alarmRinging);
      root.alarmName = payload.alarmName || "";
      if (!wasRinging && root.alarmRinging) {
        root.openWidget("shutdown");
      }
      root.breakPendingTarget = payload.breakPending || "";
      root.breakRemaining = Number(payload.breakRemaining || 0);
      root.breakPhase = payload.breakPhase || "";
      if (payload.breakWorkMin)
        root.breakWorkMinutes = Number(payload.breakWorkMin);
      if (payload.breakDurationMin)
        root.breakDurationMinutes = Number(payload.breakDurationMin);
      if (payload.breakRepeat !== undefined)
        root.breakAutoRepeat = Boolean(Number(payload.breakRepeat));
      else
        root.breakAutoRepeat = false;
      if (root.shutdownPendingTarget.length > 0)
        root.shutdownStatus = "Pending " + root.shutdownPendingTarget + " · " + root.shutdownRemainingLabel() + " left";
      else if (root.alarmRinging)
        root.shutdownStatus = root.alarmName.length > 0 ? "Alarm: " + root.alarmName + " is ringing!" : "Alarm is ringing";
      else if (root.alarmPendingTarget.length > 0) {
        const namePart = root.alarmName.length > 0 ? root.alarmName + " · " : "Alarm ";
        root.shutdownStatus = namePart + root.alarmPendingTarget + " · " + root.timerRemainingLabel(root.alarmRemaining) + " left";
      }
      else if (root.breakPhase === "break")
        root.shutdownStatus = "Break time · " + root.timerRemainingLabel(root.breakRemaining) + " left";
      else if (root.breakPhase === "finished")
        root.shutdownStatus = "Break finished";
      else if (root.breakPendingTarget.length > 0)
        root.shutdownStatus = "Break timer " + root.breakPendingTarget + " · " + root.timerRemainingLabel(root.breakRemaining) + " left";
      else if (root.shutdownCustomTarget.length > 0)
        root.shutdownStatus = "Shutdown set " + root.shutdownCustomTarget;
      else
        root.shutdownStatus = "No shutdown timer set";
    } catch (error) {
      root.shutdownStatus = "Could not read shutdown timer";
    }
  }
  function runShutdownTimer(args) {
    if (shutdownTimerAction.running) shutdownTimerAction.running = false;
    shutdownTimerAction.exec(["@shutdownTimerTool@"].concat(args));
  }
  function refreshShutdownStatus() {
    root.runShutdownTimer(["status"]);
  }
  function scheduleShutdown() {
    root.runShutdownTimer(["schedule-in", String(root.shutdownDelayMinutes)]);
  }
  function scheduleShutdownAfterAgents() {
    root.runShutdownTimer(["schedule-after-agents"]);
  }
  function scheduleAlarm() {
    const name = root.alarmNameDraft.trim();
    if (name.length > 0)
      root.runShutdownTimer(["schedule-alarm-in", String(root.shutdownDelayMinutes), name]);
    else
      root.runShutdownTimer(["schedule-alarm-in", String(root.shutdownDelayMinutes)]);
  }
  function snoozeAlarm() {
    root.runShutdownTimer(["snooze-alarm", "5"]);
  }
  function scheduleBreak() {
    if (!root.breaksEnabled)
      return;
    root.runShutdownTimer(["schedule-break-in", String(root.breakWorkMinutes), String(root.breakDurationMinutes), root.breakAutoRepeat ? "1" : "0"]);
  }
  function scheduleSelectedTimer() {
    if (root.shutdownTimerMode === "alarm")
      root.scheduleAlarm();
    else if (root.shutdownTimerMode === "break")
      root.scheduleBreak();
    else
      root.scheduleShutdown();
  }
  function cancelPendingShutdown() {
    root.runShutdownTimer(["cancel-pending"]);
  }
  function cancelAlarm() {
    root.runShutdownTimer(["cancel-alarm"]);
  }
  function acknowledgeAlarm() {
    root.runShutdownTimer(["acknowledge-alarm"]);
  }
  function cancelBreak() {
    root.runShutdownTimer(["cancel-break"]);
  }
  function acknowledgeBreak() {
    root.runShutdownTimer(["acknowledge-break"]);
  }
  function cancelSelectedTimer() {
    if (root.shutdownTimerMode === "alarm")
      root.cancelAlarm();
    else if (root.shutdownTimerMode === "break")
      root.cancelBreak();
    else
      root.cancelPendingShutdown();
  }
  function notificationTimeLabel(notification) {
    if (!notification) return "";
    const candidates = [
      notification.receivedAt,
      notification.time,
      notification.timestamp,
      notification.created,
      notification.createdAt,
      notification.sentAt,
      notification.date,
      notification.timestampMs
    ];
    for (let i = 0; i < candidates.length; i++) {
      const value = candidates[i];
      let date = null;
      if (typeof value === "number") {
        date = value > 0 ? new Date(value < 1e12 ? value * 1000 : value) : null;
      } else if (typeof value === "string") {
        const asNumber = Number(value);
        if (Number.isFinite(asNumber))
          date = new Date(asNumber < 1e12 ? asNumber * 1000 : asNumber);
        else if (value.length > 0) {
          const parsed = Date.parse(value);
          date = Number.isFinite(parsed) ? new Date(parsed) : null;
        }
      } else if (value instanceof Date) {
        date = value;
      }
      if (date && Number.isFinite(date.getTime()))
        return Qt.formatDateTime(date, "HH:mm");
    }
    return "";
  }
  function notificationIsCritical(notification) {
    return notification !== null
      && notification !== undefined
      && notification.urgency === NotificationUrgency.Critical;
  }
  function notificationAccent(notification) {
    if (root.notificationIsCritical(notification)) return Theme.danger;
    if (notification && notification.urgency === NotificationUrgency.Low) return Theme.muted;
    return Theme.accent;
  }
  function notificationFallbackIcon(notification) {
    return root.notificationIsCritical(notification) ? "dialog-warning" : "dialog-information";
  }
  function notificationTintedSurface(base, tint, amount) {
    return Qt.rgba(
      base.r * (1 - amount) + tint.r * amount,
      base.g * (1 - amount) + tint.g * amount,
      base.b * (1 - amount) + tint.b * amount,
      1
    );
  }
  function filteredClipboardEntries() {
    const query = root.clipboardFilter.trim().toLowerCase();
    if (query.length === 0) return root.clipboardEntries;
    return root.clipboardEntries.filter(entry =>
      String(entry.preview || "").toLowerCase().includes(query) ||
      String(entry.searchText || "").toLowerCase().includes(query) ||
      String(entry.sourceName || "").toLowerCase().includes(query) ||
      String(entry.id || "").toLowerCase().includes(query));
  }
  function runClipboardAction(action, entry) {
    if (clipboardAction.running) clipboardAction.running = false;
    if (action === "wipe") {
      clipboardAction.exec(["@clipboardTool@", "wipe"]);
      root.clipboardStatus = "Clearing history...";
      root.closeWidget();
      return;
    }
    if (!entry || !entry.line) return;
    clipboardAction.exec(["@clipboardTool@", action, entry.line, entry.mimeType || ""]);
    root.clipboardStatus = action === "copy" ? "Copied" : "Removed";
    if (action === "copy") root.closeWidget();
  }
  function screenshotDisplayRect(canvas, image) {
    const paintedWidth = image.paintedWidth || canvas.width;
    const paintedHeight = image.paintedHeight || canvas.height;
    return {
      x: (canvas.width - paintedWidth) / 2,
      y: (canvas.height - paintedHeight) / 2,
      width: paintedWidth,
      height: paintedHeight
    };
  }
  function screenshotPointFromCanvas(mouse, canvas, image) {
    if (root.screenshotPath.length === 0 || image.sourceSize.width <= 0 || image.sourceSize.height <= 0)
      return null;
    const rect = root.screenshotDisplayRect(canvas, image);
    if (mouse.x < rect.x || mouse.y < rect.y || mouse.x > rect.x + rect.width || mouse.y > rect.y + rect.height)
      return null;
    return {
      x: Math.max(0, Math.min(image.sourceSize.width, (mouse.x - rect.x) / rect.width * image.sourceSize.width)),
      y: Math.max(0, Math.min(image.sourceSize.height, (mouse.y - rect.y) / rect.height * image.sourceSize.height))
    };
  }
  function screenshotDrawStroke(context, stroke, canvas, image) {
    if (!stroke || !stroke.points || stroke.points.length === 0 || image.sourceSize.width <= 0 || image.sourceSize.height <= 0)
      return;
    const rect = root.screenshotDisplayRect(canvas, image);
    context.strokeStyle = stroke.color || root.screenshotInk;
    context.fillStyle = stroke.color || root.screenshotInk;
    context.lineWidth = Math.max(1, (stroke.width || root.screenshotInkWidth) * rect.width / image.sourceSize.width);
    context.lineCap = "round";
    context.lineJoin = "round";
    context.beginPath();
    for (let index = 0; index < stroke.points.length; index++) {
      const point = stroke.points[index];
      const x = rect.x + point.x / image.sourceSize.width * rect.width;
      const y = rect.y + point.y / image.sourceSize.height * rect.height;
      if (index === 0) context.moveTo(x, y);
      else context.lineTo(x, y);
    }
    if (stroke.points.length === 1) {
      const point = stroke.points[0];
      const x = rect.x + point.x / image.sourceSize.width * rect.width;
      const y = rect.y + point.y / image.sourceSize.height * rect.height;
      context.arc(x, y, context.lineWidth / 2, 0, Math.PI * 2);
      context.fill();
    } else {
      context.stroke();
    }
  }
  function screenshotDrawText(context, annotation, canvas, image) {
    if (!annotation || !annotation.text || image.sourceSize.width <= 0 || image.sourceSize.height <= 0)
      return;
    const rect = root.screenshotDisplayRect(canvas, image);
    const x = rect.x + annotation.x / image.sourceSize.width * rect.width;
    const y = rect.y + annotation.y / image.sourceSize.height * rect.height;
    const size = Math.max(8, (annotation.size || root.screenshotTextSize) * rect.width / image.sourceSize.width);
    context.font = "700 " + size + "px \"" + Theme.fontSans + "\"";
    context.textBaseline = "top";
    context.lineJoin = "round";
    context.strokeStyle = "rgba(0, 0, 0, 0.72)";
    context.lineWidth = Math.max(2, size / 9);
    context.fillStyle = annotation.color || root.screenshotInk;
    context.strokeText(annotation.text, x, y);
    context.fillText(annotation.text, x, y);
  }
  function screenshotDrawAnnotation(context, annotation, canvas, image) {
    if (!annotation) return;
    if (annotation.type === "text") root.screenshotDrawText(context, annotation, canvas, image);
    else root.screenshotDrawStroke(context, annotation, canvas, image);
  }
  function addScreenshotText(point) {
    const text = root.screenshotTextDraft.trim();
    if (!point || text.length === 0) return;
    root.screenshotAnnotations = root.screenshotAnnotations.concat([{
      type: "text",
      text,
      x: point.x,
      y: point.y,
      color: root.screenshotInk,
      size: root.screenshotTextSize
    }]);
    screenshotCanvas.requestPaint();
  }
  function dateKey(date) {
    return Qt.formatDateTime(date, "yyyy-MM-dd");
  }
  function calendarDateFromKey(value) {
    const parts = String(value || "").split("-");
    if (parts.length !== 3)
      return null;
    const year = Number(parts[0]);
    const month = Number(parts[1]);
    const day = Number(parts[2]);
    if (!Number.isFinite(year) || !Number.isFinite(month) || !Number.isFinite(day))
      return null;
    const parsed = new Date(year, month - 1, day, 12, 0, 0);
    if (parsed.getFullYear() !== year || parsed.getMonth() !== month - 1 || parsed.getDate() !== day)
      return null;
    return parsed;
  }
  function selectCalendarDate(value, syncMonth) {
    const parsed = root.calendarDateFromKey(value);
    if (!parsed)
      return;
    root.calendarSelectedDate = root.dateKey(parsed);
    if (syncMonth !== false) {
      root.calendarMonthOffset = (parsed.getFullYear() - clock.date.getFullYear()) * 12
        + parsed.getMonth() - clock.date.getMonth();
    }
  }
  function shiftCalendarSelectedDate(days) {
    const selected = root.calendarDateFromKey(root.calendarSelectedDate);
    if (!selected)
      return;
    selected.setDate(selected.getDate() + Number(days || 0));
    root.selectCalendarDate(root.dateKey(selected), true);
  }
  function weatherGlyph() {
    return root.weatherGlyphForCode(root.weatherData ? root.weatherData.weatherCode : NaN);
  }
  function weatherGlyphForCode(code) {
    const value = Number(code);
    if (!Number.isFinite(value)) return "󰖙";
    const codeValue = Math.trunc(value);
    if (codeValue === 0) return "󰖙";
    if ([1, 2, 3].includes(codeValue)) return "󰖐";
    if ([45, 48].includes(codeValue)) return "󰖑";
    if ([51, 53, 55, 56, 57].includes(codeValue)) return "󰖗";
    if ([61, 63, 65, 66, 67, 80, 81, 82].includes(codeValue)) return "󰖖";
    if ([71, 73, 75, 77].includes(codeValue)) return "󰼶";
    if ([95, 96, 99].includes(codeValue)) return "󰖓";
    return "󰖙";
  }
  function weatherIconKindForCode(code) {
    const value = Number(code);
    if (!Number.isFinite(value)) return "cloud";
    const codeValue = Math.trunc(value);
    if (codeValue === 0) return "sun";
    if ([1, 2].includes(codeValue)) return "partly";
    if ([51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82].includes(codeValue)) return "rain";
    if ([71, 73, 75, 77].includes(codeValue)) return "snow";
    if ([95, 96, 99].includes(codeValue)) return "storm";
    return "cloud";
  }
  function weatherIconKind() {
    return root.weatherIconKindForCode(root.weatherData ? root.weatherData.weatherCode : NaN);
  }
  function weatherColorForCode(code) {
    const value = Number(code);
    if (!Number.isFinite(value)) return Theme.accent;
    const codeValue = Math.trunc(value);
    if (codeValue === 0) return "#facc15";
    if ([1, 2].includes(codeValue)) return "#38bdf8";
    if (codeValue === 3) return "#94a3b8";
    if ([45, 48].includes(codeValue)) return "#a78bfa";
    if ([51, 53, 55, 56, 57].includes(codeValue)) return "#22d3ee";
    if ([61, 63, 65, 66, 67, 80, 81, 82].includes(codeValue)) return "#3b82f6";
    if ([71, 73, 75, 77].includes(codeValue)) return "#e0f2fe";
    if ([95, 96, 99].includes(codeValue)) return "#f59e0b";
    return Theme.accent;
  }
  function weatherSurfaceForCode(code) {
    const value = Number(code);
    if (!Number.isFinite(value)) return Theme.surface;
    const codeValue = Math.trunc(value);
    if (codeValue === 0) return "#2f2a12";
    if ([1, 2].includes(codeValue)) return "#102b38";
    if (codeValue === 3) return "#1e293b";
    if ([45, 48].includes(codeValue)) return "#261f3b";
    if ([51, 53, 55, 56, 57].includes(codeValue)) return "#10313a";
    if ([61, 63, 65, 66, 67, 80, 81, 82].includes(codeValue)) return "#14264a";
    if ([71, 73, 75, 77].includes(codeValue)) return "#1f3442";
    if ([95, 96, 99].includes(codeValue)) return "#3a2410";
    return Theme.surface;
  }
  function weatherShortDate(isoDate) {
    if (!isoDate) return "-";
    const parts = isoDate.split("-");
    if (parts.length === 3) return `${parts[2]}.${parts[1]}`;
    return isoDate;
  }
  function weatherHourLabel(isoTime) {
    if (!isoTime || isoTime.length < 16) return "-";
    return isoTime.substring(11, 16);
  }
  function weatherIsToday(isoDate) {
    return isoDate === root.dateKey(clock.date);
  }
  function weatherIsCurrentHour(isoTime) {
    if (!isoTime || isoTime.length < 13) return false;
    return isoTime.substring(0, 13) === Qt.formatDateTime(clock.date, "yyyy-MM-ddTHH");
  }
  // Multi-day items (spanStart/spanEnd) and future runs of repeating tasks
  // (coverDays) belong on every day they cover, not only their first date.
  function calendarItemCovers(event, date) {
    if (!event || !date) return false;
    const first = event.spanStart || event.date;
    const last = event.spanEnd || event.date;
    if (first && first <= date && date <= last) return true;
    return Boolean(event.coverDays && event.coverDays[date]);
  }
  // A timed event shown on a later day of its span reads as all day there.
  // startTime/endTime stay intact so editing it still loads the real times.
  function calendarItemOnDay(event, date) {
    const copy = Object.assign({}, event);
    copy.nowMarker = false;
    copy.nowThrough = false;
    copy.continued = !event.task && date !== event.date && !event.allDay;
    if (copy.continued) copy.allDay = true;
    copy.sortMinutes = root.calendarAgendaSortMinutes(copy);
    return copy;
  }
  // Compact (dell) paging: split a day's items into what fits the cell's
  // pixel budget plus an overflow count for a "+N more" chip. Desktop shows
  // everything uncapped. Heights mirror the compact chip minimums above, so
  // keep the two in sync.
  function calendarCellChipHeight(item) {
    const base = root.calendarEventChipHeight(item);
    if (item.task || root.calendarEventTimeRange(item) === "") return Math.max(26, base);
    return Math.max(36, base);
  }
  function calendarDayOverflow(date, limit) {
    if (!date) return 0;
    const count = root.calendarEvents
      .filter(event => root.calendarItemCovers(event, date) && !root.calendarTaskIsGeneral(event))
      .length;
    return Math.max(0, count - (limit || 3));
  }
  function calendarEventSpanMinutes(event) {
    if (!event || !event.startTime || !event.endTime || event.allDay || event.task)
      return 0;
    const start = root.calendarMinutesFromClock(event.startTime, -1);
    const end = root.calendarMinutesFromClock(event.endTime, -1);
    if (start < 0 || end <= start) return 0;
    return end - start;
  }
  function calendarEventTimeRange(event) {
    if (!event || event.allDay || event.task || !event.startTime) return "";
    return event.endTime ? event.startTime + "-" + event.endTime : event.startTime;
  }
  function calendarEventChipHeight(event) {
    const minutes = root.calendarEventSpanMinutes(event);
    if (minutes <= 0) return 20;
    return Math.max(20, Math.min(64, Math.round(20 + (minutes - 30) * 0.25)));
  }
  function calendarEventStartDate(event) {
    if (!event || !event.date || !event.startTime || event.allDay || event.task || event.completed)
      return null;
    const date = new Date(event.date + "T" + event.startTime + ":00");
    return Number.isFinite(date.getTime()) ? date : null;
  }
  function calendarEventMinutesUntil(event) {
    const date = root.calendarEventStartDate(event);
    if (!date) return null;
    return Math.ceil((date.getTime() - clock.date.getTime()) / 60000);
  }
  function todayActiveTasks(limit) {
    const today = root.dateKey(clock.date);
    const tasks = root.calendarEvents
      .filter(event => Boolean(event.task) && !Boolean(event.completed) && root.calendarItemCovers(event, today))
      .filter(event => !root.calendarTaskIsGeneral(event))
      .slice()
      .sort((a, b) => String(a.title || "").localeCompare(String(b.title || "")));
    return limit === undefined ? tasks : tasks.slice(0, limit);
  }
  function calendarDateLabel(date) {
    if (!date) return "";
    const today = root.dateKey(clock.date);
    const tomorrowDate = new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate() + 1);
    const tomorrow = root.dateKey(tomorrowDate);
    if (date === today) return "today";
    if (date === tomorrow) return "tomorrow";
    return Qt.formatDateTime(new Date(date + "T00:00:00"), "ddd d.MM");
  }
  function calendarEventSortMinutes(event) {
    if (!event || event.task) return 2400;
    if (event.allDay) return -1;
    return root.calendarMinutesFromClock(event.startTime, 0);
  }
  // Timed items sort by their own start minute so the now-line lands between
  // past and upcoming, not before morning items; untimed tasks sink to the end.
  function calendarAgendaSortMinutes(event) {
    if (!event.task && event.allDay) return -1;
    if (event.startTime) return root.calendarMinutesFromClock(event.startTime, 0);
    return event.task ? 1500 : -1;
  }
  // Tasks from these lists show only in the Lists tab, never on the
  // calendar views or in the 3 dated tasks a day limit (kalendarz_spec.md).
  function calendarTaskIsGeneral(event) {
    if (!event || !Boolean(event.task)) return false;
    const category = String(event.source || event.taskListName || "").trim().toLowerCase();
    return category === "to watch" || category === "ideas" || category === "bespotted";
  }
  function calendarTaskSortKey(task) {
    if (!task || !task.date) return "9999-99-99";
    return task.date;
  }
  function nextAgendaEvent() {
    const today = root.dateKey(clock.date);
    const nowMinutes = clock.date.getHours() * 60 + clock.date.getMinutes();
    const candidates = root.calendarEvents
      .filter(event => !Boolean(event.task) && !Boolean(event.completed) && event.date >= today)
      .filter(event => event.date !== today || event.allDay || !event.startTime || root.calendarMinutesFromClock(event.startTime, 0) >= nowMinutes - 5)
      .slice()
      .sort((a, b) => a.date.localeCompare(b.date) || root.calendarEventSortMinutes(a) - root.calendarEventSortMinutes(b) || String(a.title || "").localeCompare(String(b.title || "")));
    return candidates.length > 0 ? candidates[0] : null;
  }
  function agendaEventTimeLabel(event) {
    if (!event) return "";
    if (event.allDay) return "all day";
    return event.startTime || "";
  }
  function agendaCompactDateLabel(date) {
    if (!date) return "";
    const today = root.dateKey(clock.date);
    const tomorrowDate = new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate() + 1);
    const tomorrow = root.dateKey(tomorrowDate);
    if (date === today) return "";
    if (date === tomorrow) return "tmr";
    return Qt.formatDateTime(new Date(date + "T00:00:00"), "d.MM");
  }
  function agendaEventPrimaryLabel(event) {
    if (!event) return "none";
    if (event.allDay) return "all";
    if (event.date === root.dateKey(clock.date)) return event.startTime || "--:--";
    return root.agendaCompactDateLabel(event.date);
  }
  function agendaEventRelativeLabel(event) {
    if (!event) return "";
    const minutes = root.calendarEventMinutesUntil(event);
    if (minutes !== null && event.date === root.dateKey(clock.date)) {
      if (minutes <= 0) return "now";
      if (minutes < 60) return "in " + minutes + "m";
      return "in " + Math.floor(minutes / 60) + "h " + String(minutes % 60).padStart(2, "0");
    }
    return root.calendarDateLabel(event.date);
  }
  function agendaTasks(limit) {
    const tasks = root.calendarEvents
      .filter(event => Boolean(event.task) && !Boolean(event.completed))
      .slice()
      .sort((a, b) => root.calendarTaskSortKey(a).localeCompare(root.calendarTaskSortKey(b)) || String(a.title || "").localeCompare(String(b.title || "")));
    return limit === undefined ? tasks : tasks.slice(0, limit);
  }
  function agendaOverdueTaskCount() {
    const today = root.dateKey(clock.date);
    return root.calendarEvents.filter(event => Boolean(event.task) && !Boolean(event.completed) && event.date < today && !root.calendarTaskIsGeneral(event)).length;
  }
  function agendaTodayTaskCount() {
    const today = root.dateKey(clock.date);
    return root.calendarEvents
      .filter(event => Boolean(event.task) && !Boolean(event.completed) && root.calendarItemCovers(event, today))
      .filter(event => !root.calendarTaskIsGeneral(event))
      .length;
  }
  function agendaTaskDateLabel(task) {
    if (!task || !task.date) return "";
    const today = root.dateKey(clock.date);
    if (task.date < today) return "overdue";
    return root.calendarDateLabel(task.date);
  }
  function upcomingEvents(limit, fromDate) {
    const firstDate = fromDate || dateKey(clock.date);
    return root.calendarEvents
      .filter(event => event.date >= firstDate)
      .slice()
      .sort((a, b) => a.date.localeCompare(b.date) || a.title.localeCompare(b.title))
      .slice(0, limit || 10);
  }
  function calendarTaskListPriority(list) {
    const name = String(list && list.name || "").trim().toLowerCase();
    if (name === "synced calendar") return 0;
    if (name === "todo") return 1;
    if (name === "tasks" || name === "zadania") return 2;
    return 3;
  }
  function sortedCalendarTaskLists(lists) {
    return (lists || []).slice().sort((a, b) =>
      root.calendarTaskListPriority(a) - root.calendarTaskListPriority(b)
        || String(a.name || "").localeCompare(String(b.name || "")));
  }
  function calendarClock(minutes) {
    const normalized = ((minutes % 1440) + 1440) % 1440;
    const hour = Math.floor(normalized / 60);
    const minute = normalized % 60;
    return String(hour).padStart(2, "0") + ":" + String(minute).padStart(2, "0");
  }
  function calendarTimeOptions() {
    const options = [];
    for (let minutes = 0; minutes < 1440; minutes += 15)
      options.push(root.calendarClock(minutes));
    return options;
  }
  function setCalendarStartClock(value) {
    root.calendarEventStartMinutes = root.calendarMinutesFromClock(value, root.calendarEventStartMinutes);
  }
  function setCalendarEndClock(value) {
    root.calendarEventDurationMinutes = root.calendarDurationFromClocks(root.calendarClock(root.calendarEventStartMinutes), value);
  }
  function adjustCalendarStart(delta) {
    root.calendarEventStartMinutes = ((root.calendarEventStartMinutes + delta) % 1440 + 1440) % 1440;
  }
  function adjustCalendarDuration(delta) {
    root.calendarEventDurationMinutes = Math.max(15, Math.min(480, root.calendarEventDurationMinutes + delta));
  }
  function adjustCalendarTime(action, delta) {
    if (action === "start") root.adjustCalendarStart(delta);
    else if (action === "duration") root.adjustCalendarDuration(delta);
  }
  function calendarMinutesFromClock(value, fallback) {
    if (!value || value.length < 5) return fallback;
    const hour = Number(value.substring(0, 2));
    const minute = Number(value.substring(3, 5));
    if (!Number.isFinite(hour) || !Number.isFinite(minute)) return fallback;
    return Math.max(0, Math.min(1439, hour * 60 + minute));
  }
  function calendarDurationFromClocks(start, end) {
    const startMinutes = root.calendarMinutesFromClock(start, root.calendarEventStartMinutes);
    const endMinutes = root.calendarMinutesFromClock(end, startMinutes + root.calendarEventDurationMinutes);
    let duration = endMinutes - startMinutes;
    if (duration <= 0) duration += 1440;
    return Math.max(15, Math.min(480, duration));
  }
  function resetCalendarEditor() {
    root.calendarEntryMode = "event";
    root.calendarTitleDraft = "";
    root.calendarStartDraft = "";
    root.calendarEndDraft = "";
    root.calendarEditingHref = "";
    root.calendarEditingKind = "";
    root.calendarAllDay = false;
    root.calendarRepeat = "none";
    root.calendarRepeatOriginal = "none";
    root.calendarEditingOccurrence = "";
    root.calendarEditingRecurring = false;
    root.calendarEditingOverride = false;
    root.calendarDeleteChoice = false;
  }
  function calendarStatusText() {
    if (!root.calendarStale) return root.calendarError;
    const since = root.calendarStaleSince ? new Date(root.calendarStaleSince) : null;
    const when = since && Number.isFinite(since.getTime()) ? Qt.formatDateTime(since, "d.MM HH:mm") : "earlier";
    return "Offline, showing data from " + when + (root.calendarError ? ": " + root.calendarError : "");
  }
  function completeCalendarTask(href) {
    if (!href || calendarTaskAction.running)
      return;
    root.runCalendarAction(["@calendarTask@", "complete-task", href]);
  }
  function openCalendarNote(noteId) {
    if (!noteId || calendarTaskAction.running)
      return;
    root.runCalendarAction(["@calendarTask@", "open-note", String(noteId)]);
  }
  function undoCalendarChange() {
    if (!root.calendarCanUndo || calendarTaskAction.running)
      return;
    root.runCalendarAction(["@calendarTask@", "undo"]);
  }
  function runCalendarAction(args) {
    calendarTaskAction.actionName = args.length > 1 ? args[1] : "";
    calendarTaskAction.exec(args);
  }
  function refreshCalendar() {
    if (calendarQuery.running)
      calendarQuery.refreshQueued = true;
    else
      calendarQuery.running = true;
  }
  function resetOverallTodoEditor() {
    root.overallTodoEditingHref = "";
    root.overallTodoDraft = "";
    root.overallTodoHasDate = false;
    root.overallTodoHasStart = false;
    root.overallTodoStartDate = "";
    root.overallTodoStartOriginal = "";
    root.overallTodoRepeat = "none";
    root.overallTodoRepeatOriginal = "none";
  }
  function shiftDateKey(value, days) {
    const parsed = root.calendarDateFromKey(value);
    if (!parsed) return value;
    parsed.setDate(parsed.getDate() + days);
    return root.dateKey(parsed);
  }
  function nextEventSummary() {
    const events = upcomingEvents(1);
    if (events.length === 0) return "No upcoming events";
    const event = events[0];
    const date = Qt.formatDateTime(new Date(event.date + "T00:00:00"), "ddd, d MMM");
    const time = event.allDay ? "all day" : (event.startTime || "");
    return date + (time ? " · " + time : "") + "\n" + event.title;
  }
  IpcHandler {
    target: "lock"
    function lock(): void { Quickshell.execDetached(["secure-session-lock"]); }
  }

  NotificationCenter {
    id: notificationCenter
    onReceived: notification => {
      root.latestNotification = notification;
      // Auto shutdown (and any other critical) warnings must get through
      // even with DND on, so the machine never dies without a warning.
      if (root.notificationsSilenced && !root.notificationIsCritical(notification)) return;
      root.notificationPopupVisible = true;
      popupTimer.restart();
    }
  }
  Timer {
    id: popupTimer
    interval: root.notificationIsCritical(root.latestNotification) ? 10000 : 5000
    onTriggered: root.notificationPopupVisible = false
  }

  GlobalShortcut {
    name: "powerMenu"
    description: "Toggle power menu"
    onPressed: {
      root.closeWidget();
      root.keybindHelpVisible = false;
      root.launcherVisible = false;
      root.notificationHistoryVisible = false;
      root.powerVisible = !root.powerVisible;
    }
  }
  GlobalShortcut {
    name: "toggleBar"
    description: "Toggle desktop bar"
    onPressed: root.barVisible = !root.barVisible
  }

  PwObjectTracker { objects: Pipewire.nodes.values.filter(node => node.audio !== null) }

  Variants {
    model: Quickshell.screens
    PanelWindow {
      id: bar
      required property var modelData
      screen: modelData
      visible: root.barVisible && modelData.name === root.primaryScreenName()
      color: Theme.background
      implicitWidth: 44
      anchors { top: true; right: true; bottom: true }
      exclusiveZone: visible ? 44 : 0

      MouseArea {
        anchors.fill: parent
        onClicked: if (!root.screenshotCaptureActive) root.closeTransientPanels()
      }

      Item {
        anchors.fill: parent
        anchors.margins: 3

        BarWorkspaceList {
          id: workspaceStack
          shell: root
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
        }

        Item {
          id: calendarBarRegion
          anchors.top: workspaceStack.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: barActionStack.top
          anchors.topMargin: 8
          anchors.bottomMargin: 8
          clip: true

        ColumnLayout {
          id: calendarBarStack
          anchors.centerIn: parent
          width: 38
          spacing: 7
          visible: calendarBarRegion.height >= 56

          Item {
            id: agendaEventCard
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 36
            Layout.preferredHeight: 48
            readonly property var nextEvent: root.nextAgendaEvent()
            readonly property bool urgent: {
              const minutes = nextEvent ? root.calendarEventMinutesUntil(nextEvent) : null;
              return minutes !== null && nextEvent.date === root.dateKey(clock.date) && minutes < 60;
            }
            readonly property int todayCount: root.agendaTodayTaskCount()

            ColumnLayout {
              anchors.fill: parent
              spacing: 0
              Text {
                Layout.fillWidth: true
                text: agendaEventCard.urgent ? "󰀦" : "󰃭"
                color: agendaEventCard.urgent ? Theme.danger : (agendaEventCard.nextEvent ? Theme.accent : Theme.muted)
                font.family: Theme.fontIcon
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
              }
              Text {
                Layout.fillWidth: true
                text: root.agendaEventPrimaryLabel(agendaEventCard.nextEvent)
                color: agendaEventCard.urgent ? Theme.danger : (agendaEventCard.nextEvent ? Theme.text : Theme.muted)
                font.family: Theme.fontMono
                font.pixelSize: 9
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
              }
              Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 2
                Text {
                  text: "󰄬"
                  color: agendaEventCard.urgent ? Theme.danger : (agendaEventCard.todayCount > 0 ? Theme.accent : Theme.muted)
                  font.family: Theme.fontIcon
                  font.pixelSize: 9
                }
                Text {
                  text: String(agendaEventCard.todayCount)
                  color: agendaEventCard.urgent ? Theme.danger : (agendaEventCard.todayCount > 0 ? Theme.text : Theme.muted)
                  font.family: Theme.fontMono
                  font.pixelSize: 9
                  font.bold: true
                }
              }
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (agendaEventCard.nextEvent && agendaEventCard.nextEvent.date)
                  root.selectCalendarDate(agendaEventCard.nextEvent.date, true);
                root.toggleWidget("calendar");
              }
            }
          }
        }
        }

        ColumnLayout {
          id: barActionStack
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          spacing: 7

        Rectangle {
          Layout.alignment: Qt.AlignHCenter
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          id: trayToggle
          radius: 8
          color: root.barWidgetBackground("tray")
          border.color: root.barWidgetBorder("tray")
          border.width: 1
          Text {
            anchors.centerIn: parent
            text: "󰅁"
            color: root.barWidgetText("tray", Theme.text)
            font.family: Theme.fontIcon
            font.pixelSize: 16
          }
          MouseArea {
            id: trayToggleMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleWidget("tray")
          }
        }

        Rectangle {
          Layout.alignment: Qt.AlignHCenter
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          id: kanataIcon
          radius: 8
          color: {
            if (!root.kanataKnown) return Theme.surface;
            return root.kanataActive ? Theme.accent : "transparent";
          }
          border.color: !root.kanataKnown ? Theme.danger : (root.kanataActive ? Theme.accent : Theme.border)
          border.width: 1
          Text {
            anchors.centerIn: parent
            text: ""
            color: root.kanataActive ? Theme.background : (root.kanataKnown ? Theme.text : Theme.danger)
            font.family: Theme.fontIcon
            font.pixelSize: 18
            font.bold: true
          }
          MouseArea {
            anchors.fill: parent
            id: kanataMouse
            cursorShape: Qt.PointingHandCursor
            propagateComposedEvents: true
            onClicked: {
              if (kanataToggleAction.running) return;
              kanataToggleAction.running = true;
            }
          }
        }

        Rectangle {
          Layout.alignment: Qt.AlignHCenter
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          id: dndIcon
          radius: 8
          color: {
            if (root.dndEnabled) return Theme.accent;
            return root.cs2Running ? Theme.warning : "transparent";
          }
          border.color: {
            if (root.dndEnabled) return Theme.accent;
            return root.cs2Running ? Theme.warning : "transparent";
          }
          border.width: 1
          Text {
            anchors.centerIn: parent
            text: root.notificationsSilenced ? "󰂛" : "󰂚"
            color: root.notificationsSilenced ? Theme.background : Theme.text
            font.family: Theme.fontIcon
            font.pixelSize: 18
          }
          MouseArea {
            anchors.fill: parent
            id: dndMouse
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (dndToggleAction.running) return;
              dndToggleAction.running = true;
            }
          }
        }

        Item {
          Layout.alignment: Qt.AlignHCenter
          id: batteryButton
          // Only on machines that actually have a pack: grajpap is a desktop and
          // a permanent "no battery" glyph there would just be noise.
          visible: root.batteryHasPack
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          implicitWidth: 34
          implicitHeight: 34
          ToolTip.visible: false
          Rectangle {
            anchors.fill: parent
            radius: 8
            color: root.barWidgetBackground("battery")
            border.color: root.barWidgetBorder("battery")
            border.width: 1
          }
          // Cell outline plus a fill bar whose width tracks the charge, so the
          // level is readable at a glance without opening the panel.
          Item {
            anchors.centerIn: parent
            width: 18
            height: 12
            Rectangle {
              id: batteryGlyphCell
              anchors.verticalCenter: parent.verticalCenter
              width: 16
              height: 10
              radius: 2.5
              color: "transparent"
              border.color: Theme.border
              border.width: 1.2
              Rectangle {
                x: 1.5
                y: 1.5
                height: parent.height - 3
                radius: 1.5
                color: root.batteryBarColor
                width: root.batteryCapacity < 0
                  ? 0
                  : Math.max(0, (parent.width - 3) * Math.min(1, root.batteryCapacity / 100))
                Behavior on width { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
              }
            }
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: batteryGlyphCell.right
              anchors.leftMargin: 1
              width: 1.5
              height: 5
              radius: 0.75
              color: Theme.border
            }
          }
          MouseArea {
            id: batteryMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.showHoverWidget("battery")
            onExited: root.leaveHoverWidgetButton("battery")
            onClicked: root.showHoverWidget("battery", false)
          }
        }

        Item {
          Layout.alignment: Qt.AlignHCenter
          id: mediaButton
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          implicitWidth: 34
          implicitHeight: 34
          ToolTip.visible: false
          Rectangle {
            anchors.fill: parent
            radius: 8
            color: root.barWidgetBackground("media")
            border.color: root.barWidgetBorder("media")
            border.width: 1
          }
          Text { anchors.centerIn: parent; text: ""; color: root.barWidgetText("media", root.mediaPlayer ? Theme.text : Theme.muted); font.family: Theme.fontIcon; font.pixelSize: 17 }
          MouseArea {
            id: mediaMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.showHoverWidget("media")
            onExited: root.leaveHoverWidgetButton("media")
            onClicked: root.showHoverWidget("media", false)
          }
        }

        Item {
          Layout.alignment: Qt.AlignHCenter
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          implicitWidth: 34
          implicitHeight: 34
          id: audioButton
          Rectangle {
            anchors.fill: parent
            radius: 8
            color: root.barWidgetBackground("audio")
            border.color: root.barWidgetBorder("audio")
            border.width: 1
          }
          Text {
            id: audioGlyph
            anchors.centerIn: parent
            text: Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio
              ? (Pipewire.defaultAudioSink.audio.muted ? "󰝟" : "") : ""
            color: Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted
              ? Theme.danger
              : root.barWidgetText("audio", Theme.text)
            font.family: Theme.fontIcon
            font.pixelSize: 16
          }
          MouseArea {
            id: audioMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.showHoverWidget("audio")
            onExited: root.leaveHoverWidgetButton("audio")
            onClicked: root.showHoverWidget("audio", false)
            onWheel: wheel => {
              if (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio)
                Pipewire.defaultAudioSink.audio.volume = Math.max(0, Math.min(1.5, Pipewire.defaultAudioSink.audio.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)));
            }
          }
        }

        Item {
          Layout.alignment: Qt.AlignHCenter
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          implicitWidth: 34
          implicitHeight: 34
          id: weatherButton
          clip: true
          Rectangle {
            anchors.fill: parent
            radius: 8
            color: root.barWidgetBackground("weather")
            border.color: root.barWidgetBorder("weather")
            border.width: 1
          }
          Column {
            anchors.centerIn: parent
            width: 30
            height: 28
            spacing: 0

            Canvas {
              id: barWeatherGlyph
              anchors.horizontalCenter: parent.horizontalCenter
              width: 18
              height: 15
              readonly property color iconColor: root.barWidgetText("weather", Theme.text)
              readonly property string iconKind: root.weatherIconKind()
              onIconColorChanged: requestPaint()
              onIconKindChanged: requestPaint()
              onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.strokeStyle = iconColor;
                ctx.fillStyle = iconColor;
                ctx.lineWidth = 1.35;
                ctx.lineCap = "round";
                ctx.lineJoin = "round";

                const kind = iconKind;
                if (kind === "sun" || kind === "partly") {
                  ctx.beginPath();
                  ctx.arc(kind === "partly" ? 6 : 9, kind === "partly" ? 5 : 6, kind === "partly" ? 2.8 : 3.4, 0, Math.PI * 2);
                  ctx.stroke();
                  for (let i = 0; i < 8; i++) {
                    const angle = (Math.PI * 2 * i) / 8;
                    const cx = kind === "partly" ? 6 : 9;
                    const cy = kind === "partly" ? 5 : 6;
                    const inner = kind === "partly" ? 4.2 : 5;
                    const outer = kind === "partly" ? 5.6 : 6.5;
                    ctx.beginPath();
                    ctx.moveTo(cx + Math.cos(angle) * inner, cy + Math.sin(angle) * inner);
                    ctx.lineTo(cx + Math.cos(angle) * outer, cy + Math.sin(angle) * outer);
                    ctx.stroke();
                  }
                }
                if (kind !== "sun") {
                  ctx.beginPath();
                  ctx.moveTo(4.2, 11.8);
                  ctx.lineTo(13.4, 11.8);
                  ctx.bezierCurveTo(15.4, 11.8, 16.6, 10.5, 16.6, 8.9);
                  ctx.bezierCurveTo(16.6, 7.2, 15.2, 5.9, 13.3, 6.1);
                  ctx.bezierCurveTo(12.4, 3.7, 10.3, 2.5, 8.1, 2.9);
                  ctx.bezierCurveTo(6.1, 3.2, 4.8, 4.5, 4.2, 6.4);
                  ctx.bezierCurveTo(2.4, 6.6, 1.3, 7.8, 1.3, 9.3);
                  ctx.bezierCurveTo(1.3, 10.8, 2.5, 11.8, 4.2, 11.8);
                  ctx.stroke();
                  if (kind === "rain" || kind === "storm") {
                    for (const x of [5.5, 9, 12.5]) {
                      ctx.beginPath();
                      ctx.moveTo(x, 13.2);
                      ctx.lineTo(x - 0.9, 14.4);
                      ctx.stroke();
                    }
                  } else if (kind === "snow") {
                    for (const x of [6.2, 11.8]) {
                      ctx.beginPath();
                      ctx.moveTo(x - 0.9, 13.7);
                      ctx.lineTo(x + 0.9, 13.7);
                      ctx.moveTo(x, 12.8);
                      ctx.lineTo(x, 14.6);
                      ctx.stroke();
                    }
                  }
                }
              }
            }
            Text {
              width: parent.width
              height: 13
              text: root.weatherData && root.weatherData.temperature !== null && root.weatherData.temperature !== undefined ? Math.round(root.weatherData.temperature) + "°" : "-"
              color: root.barWidgetText("weather", Theme.text)
              font.family: Theme.fontSans
              font.pixelSize: 10
              font.bold: true
              lineHeightMode: Text.FixedHeight
              lineHeight: 13
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              minimumPixelSize: 9
              fontSizeMode: Text.Fit
            }
          }
          MouseArea {
            id: weatherMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.showHoverWidget("weather")
            onExited: root.leaveHoverWidgetButton("weather")
            onClicked: root.showHoverWidget("weather", false)
          }
        }
        Item {
          Layout.alignment: Qt.AlignHCenter
          id: shutdownButton
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          implicitWidth: 34
          implicitHeight: 34
          Rectangle {
            anchors.fill: parent
            radius: 8
            color: root.alarmRinging ? Theme.warning : (root.breakPhase === "break" ? Theme.success : root.barWidgetBackground("shutdown"))
            border.color: root.alarmRinging ? Theme.warning : (root.breakPhase === "break" ? Theme.success : root.barWidgetBorder("shutdown"))
            border.width: 1
          }
          Text {
            id: shutdownIcon
            anchors.centerIn: parent
            text: root.breakActive ? "\udb80\udd76" : (root.alarmPendingTarget.length > 0 || root.alarmRinging ? "\udb80\udc20" : "\udb81\udc25")
            color: root.alarmRinging || root.breakPhase === "break" ? Theme.background : root.barWidgetText("shutdown", Theme.text)
            font.family: Theme.fontIcon
            font.pixelSize: 17

            SequentialAnimation on opacity {
              running: root.alarmRinging || root.breakPhase === "break"
              loops: Animation.Infinite
              NumberAnimation { from: 1; to: 0.35; duration: 420; easing.type: Easing.InOutSine }
              NumberAnimation { from: 0.35; to: 1; duration: 420; easing.type: Easing.InOutSine }
              onRunningChanged: if (!running) shutdownIcon.opacity = 1
            }
          }
          MouseArea {
            id: shutdownMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.showHoverWidget("shutdown")
            onExited: root.leaveHoverWidgetButton("shutdown")
            onClicked: root.showHoverWidget("shutdown", false)
          }
        }

        Item {
          Layout.alignment: Qt.AlignHCenter
          id: clockButton
          Layout.preferredWidth: 34
          Layout.preferredHeight: 34
          implicitWidth: 34
          implicitHeight: 34
          Rectangle {
            anchors.fill: parent
            radius: 8
            color: root.barWidgetBackground("calendar")
            border.color: root.barWidgetBorder("calendar")
            border.width: 1
          }
          Text {
            anchors.fill: parent
            text: Qt.formatDateTime(clock.date, "HH\nmm")
            color: root.barWidgetText("calendar", Theme.text)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            lineHeight: 0.82
            font.family: Theme.fontSans
            font.pixelSize: 12
            font.bold: true
          }
          MouseArea {
            id: clockMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleWidget("calendar")
          }
        }
        }

      }
    }
  }

  PanelWindow {
    id: widgetWindow
    visible: root.widgetWindowShown
    focusable: true
    color: "transparent"
    anchors { top: true; left: true; right: true; bottom: true }
    margins.right: 44
    exclusionMode: ExclusionMode.Ignore

    MouseArea {
      anchors.fill: parent
      enabled: root.widgetVisible && !root.screenshotCaptureActive
      onClicked: mouse => {
        const point = mapToItem(widgetPanel, mouse.x, mouse.y);
        if (point.x < 0 || point.y < 0 || point.x > widgetPanel.width || point.y > widgetPanel.height)
          root.closeWidget();
      }
    }

    Rectangle {
      id: widgetPanel
      width: Math.min(root.widgetPreferredWidth(), root.widgetPage === "calendar" ? parent.width : parent.width - 20)
      height: Math.min(root.widgetPreferredHeight(), root.widgetPage === "calendar" ? parent.height : parent.height - 36)
      // Screenshot page floats top-center like the launcher; every other page
      // parks bottom-right next to the bar stack. Calendar keeps its own edges.
      anchors.top: root.widgetPage === "screenshot" ? parent.top : undefined
      anchors.horizontalCenter: root.widgetPage === "screenshot" ? parent.horizontalCenter : undefined
      anchors.topMargin: 0
      anchors.right: root.widgetPage === "screenshot" ? undefined : parent.right
      anchors.bottom: root.widgetPage === "screenshot" ? undefined : parent.bottom
      anchors.rightMargin: root.widgetPage === "calendar" ? 0 : 10
      anchors.bottomMargin: root.widgetPage === "calendar" ? 0 : 18
      // Screenshot page is flush against the screen top: square top corners,
      // rounded bottom ones (drawn below, uniform alpha), no border.
      radius: root.widgetPage === "screenshot" || root.widgetPage === "calendar" ? 0 : Theme.radiusLg
      // Calendar is a large reading surface: 3% see-through shows bright
      // text from the window behind as ghost letters, so it stays opaque.
      color: root.widgetPage === "screenshot" ? "transparent" : (root.widgetPage === "calendar" ? Theme.panel : root.translucentPanel)
      border.color: root.widgetPage === "screenshot" ? "transparent" : Theme.border
      border.width: root.widgetPage === "screenshot" ? 0 : 1
      clip: true
      focus: root.widgetVisible
      opacity: root.widgetVisible ? 1 : 0
      scale: root.widgetVisible ? 1 : 0.96
      transformOrigin: Item.BottomRight
      transform: Translate {
        y: root.widgetVisible ? 0 : 14
        Behavior on y { NumberAnimation { duration: root.widgetMotionMs; easing.type: Easing.OutCubic } }
      }
      HoverHandler {
        onHoveredChanged: {
          root.hoverWidgetPanelHovered = hovered;
          if (hovered)
            hoverWidgetCloseTimer.stop();
          else
            root.scheduleHoverWidgetClose(root.widgetPage);
        }
      }
      Behavior on opacity { NumberAnimation { duration: root.widgetMotionMs; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: root.widgetMotionMs; easing.type: Easing.OutCubic } }
      Behavior on width {
        enabled: root.widgetPage !== "clipboard"
        NumberAnimation { duration: root.widgetMotionMs; easing.type: Easing.OutCubic }
      }
      Behavior on height {
        enabled: root.widgetPage !== "clipboard"
        NumberAnimation { duration: root.widgetMotionMs; easing.type: Easing.OutCubic }
      }
      // Translucent panel color can't be double-stacked to square off top
      // corners (alpha would compound), so the screenshot sheet paints its
      // flush-top, rounded-bottom shape as a single uniform fill here.
      Canvas {
        visible: root.widgetPage === "screenshot"
        anchors.fill: parent
        onPaint: {
          const ctx = getContext("2d");
          ctx.clearRect(0, 0, width, height);
          const r = Theme.radiusLg;
          ctx.fillStyle = root.translucentPanel;
          ctx.beginPath();
          ctx.moveTo(0, height - r);
          ctx.lineTo(0, 0);
          ctx.lineTo(width, 0);
          ctx.lineTo(width, height - r);
          ctx.quadraticCurveTo(width, height, width - r, height);
          ctx.lineTo(r, height);
          ctx.quadraticCurveTo(0, height, 0, height - r);
          ctx.closePath();
          ctx.fill();
        }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        Component.onCompleted: requestPaint()
      }
      ColumnLayout {
        anchors.fill: parent; anchors.margins: root.widgetPage === "calendar" ? 24 : Theme.padLg; spacing: Theme.gapMd
        RowLayout {
          Layout.fillWidth: true
          // The calendar page fills the screen on dell, so it drops its title
          // bar there; Escape closes the panel instead of the x button.
          visible: root.widgetPage !== "calendar"
          Text {
            text: ({audio: "Audio", media: "Spotify", weather: "Weather", clipboard: "Clipboard", calendar: "Calendar", battery: "Battery", tools: "Tools", shutdown: root.shutdownTimerMode === "break" ? "Break timer" : (root.shutdownTimerMode === "alarm" ? "Alarm" : "Shutdown"), screenshot: "Screenshot", codex: "Codex usage", tray: "Tray"})[root.widgetPage]
            color: Theme.text; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 18; Layout.fillWidth: true
          }
          Rectangle {
            implicitWidth: 32
            implicitHeight: 32
            radius: Theme.radiusSm
            color: closeMouse.containsMouse ? Theme.accentSoft : root.hoverSurface
            Text { anchors.centerIn: parent; text: "×"; color: closeMouse.containsMouse ? Theme.text : root.secondaryText; font.family: Theme.fontSans; font.pixelSize: 20 }
            MouseArea { id: closeMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.closeWidget() }
          }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "audio"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { AudioWidget { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "codex"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { CodexUsageWindow { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "battery"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { BatteryWidget { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "tray"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { TrayWidget { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "media"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { MediaWidget { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "weather"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { WeatherWidget { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "clipboard"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { ClipboardWidget { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "tools"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { ToolsWidget { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "shutdown"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component { ShutdownWidget { shell: root } }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "screenshot"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component {
            ColumnLayout {
              Layout.fillWidth: true
              Layout.fillHeight: true
              spacing: 12
          Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: Theme.surface
            clip: true
            Image {
              id: screenshotImage
              anchors.fill: parent
              anchors.margins: 10
              source: root.screenshotPath.length > 0 ? "file://" + root.screenshotPath : ""
              fillMode: Image.PreserveAspectFit
              cache: false
              onStatusChanged: screenshotCanvas.requestPaint()
            }
            Canvas {
              id: screenshotCanvas
              anchors.fill: parent
              anchors.margins: 10
              visible: root.screenshotPath.length > 0
              onPaint: {
                const context = getContext("2d");
                context.clearRect(0, 0, width, height);
                for (const annotation of root.screenshotAnnotations)
                  root.screenshotDrawAnnotation(context, annotation, screenshotCanvas, screenshotImage);
                root.screenshotDrawStroke(context, root.screenshotCurrentStroke, screenshotCanvas, screenshotImage);
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: root.screenshotEditMode === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                enabled: root.screenshotPath.length > 0
                onPressed: mouse => {
                  const point = root.screenshotPointFromCanvas(mouse, screenshotCanvas, screenshotImage);
                  if (!point) return;
                  if (root.screenshotEditMode === "text") {
                    root.addScreenshotText(point);
                    return;
                  }
                  root.screenshotCurrentStroke = {
                    type: "stroke",
                    color: root.screenshotInk,
                    width: root.screenshotInkWidth,
                    points: [point]
                  };
                  screenshotCanvas.requestPaint();
                }
                onPositionChanged: mouse => {
                  if (root.screenshotEditMode !== "draw" || !root.screenshotCurrentStroke) return;
                  const point = root.screenshotPointFromCanvas(mouse, screenshotCanvas, screenshotImage);
                  if (!point) return;
                  root.screenshotCurrentStroke.points.push(point);
                  screenshotCanvas.requestPaint();
                }
                onReleased: {
                  if (!root.screenshotCurrentStroke) return;
                  root.screenshotAnnotations = root.screenshotAnnotations.concat([root.screenshotCurrentStroke]);
                  root.screenshotCurrentStroke = null;
                  screenshotCanvas.requestPaint();
                }
                onCanceled: {
                  root.screenshotCurrentStroke = null;
                  screenshotCanvas.requestPaint();
                }
              }
            }
            Text {
              visible: root.screenshotPath.length === 0
              anchors.centerIn: parent
              text: "No screenshot yet"
              color: Theme.muted
              font.family: Theme.fontSans
            }
          }
          RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
              model: [
                { key: "draw", label: "Draw" },
                { key: "text", label: "Text" }
              ]
              Rectangle {
                required property var modelData
                Layout.preferredWidth: 84
                implicitHeight: 34
                radius: 8
                color: root.screenshotEditMode === modelData.key ? Theme.accent : Theme.surface
                border.color: root.screenshotEditMode === modelData.key ? Theme.accent : Theme.border
                border.width: 1
                Text {
                  anchors.centerIn: parent
                  text: modelData.label
                  color: root.screenshotEditMode === modelData.key ? Theme.background : Theme.text
                  font.family: Theme.fontSans
                  font.pixelSize: 12
                  font.bold: true
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.screenshotEditMode = parent.modelData.key;
                    root.screenshotCurrentStroke = null;
                    screenshotCanvas.requestPaint();
                  }
                }
              }
            }
            TextField {
              Layout.fillWidth: true
              implicitHeight: 34
              enabled: root.screenshotEditMode === "text"
              text: root.screenshotTextDraft
              placeholderText: "Text to place"
              color: Theme.text
              placeholderTextColor: Theme.muted
              font.family: Theme.font
              font.pixelSize: 12
              cursorDelegate: root.themedCursor
              selectionColor: Theme.accent
              selectedTextColor: Theme.background
              selectByMouse: true
              background: Rectangle {
                radius: 8
                color: Theme.surface
                border.color: parent.activeFocus ? Theme.accent : Theme.border
                border.width: 1
              }
              onTextChanged: root.screenshotTextDraft = text
            }
          }
          RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: "Ink"; color: Theme.muted; font.family: Theme.fontSans; font.bold: true }
            Repeater {
              model: root.screenshotInkColors
              delegate: Rectangle {
                required property string modelData
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 15
                color: modelData
                border.color: root.screenshotInk === modelData ? Theme.text : Theme.border
                border.width: root.screenshotInk === modelData ? 3 : 1
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.screenshotInk = parent.modelData
                }
              }
            }
            Item { Layout.fillWidth: true }
          }
          RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: root.screenshotEditMode === "text" ? "Text size" : "Brush size"; color: Theme.muted; font.family: Theme.fontSans; font.bold: true }
            Item { Layout.fillWidth: true }
            Slider {
              Layout.preferredWidth: 160
              from: 2
              to: root.screenshotEditMode === "text" ? 96 : 24
              stepSize: 1
              value: root.screenshotEditMode === "text" ? root.screenshotTextSize : root.screenshotInkWidth
              onMoved: {
                if (root.screenshotEditMode === "text") root.screenshotTextSize = Math.round(value);
                else root.screenshotInkWidth = Math.round(value);
              }
            }
            Text {
              Layout.preferredWidth: 34
              horizontalAlignment: Text.AlignRight
              text: (root.screenshotEditMode === "text" ? root.screenshotTextSize : root.screenshotInkWidth) + "px"
              color: Theme.text
              font.family: Theme.fontSans
            }
          }
          RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
              Layout.fillWidth: true; implicitHeight: 40; radius: Theme.radiusSm; color: Theme.surface
              Text { anchors.centerIn: parent; text: "Undo"; color: Theme.text; font.family: Theme.font }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (root.screenshotAnnotations.length > 0) {
                    root.screenshotAnnotations = root.screenshotAnnotations.slice(0, root.screenshotAnnotations.length - 1);
                    screenshotCanvas.requestPaint();
                  }
                }
              }
            }
            Rectangle {
              Layout.fillWidth: true; implicitHeight: 40; radius: Theme.radiusSm; color: Theme.surface
              Text { anchors.centerIn: parent; text: "Save"; color: Theme.text; font.family: Theme.font }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.saveEditedScreenshot() }
            }
            Rectangle {
              Layout.fillWidth: true; implicitHeight: 40; radius: Theme.radiusSm; color: Theme.surface
              Text { anchors.centerIn: parent; text: "Copy"; color: Theme.text; font.family: Theme.font }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.copyEditedScreenshot() }
            }
            Rectangle {
              Layout.fillWidth: true; implicitHeight: 40; radius: Theme.radiusSm; color: Theme.surface
              Text { anchors.centerIn: parent; text: "Retake"; color: Theme.accent; font.family: Theme.font }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.captureScreenshot("edit", true) }
            }
              }
            }
          }
        }

        Loader {
          active: root.widgetWindowShown && root.widgetPage === "calendar"
          visible: active
          Layout.fillWidth: true
          Layout.fillHeight: true
          sourceComponent: Component {
            CalendarWidget { shell: root }
          }
        }
      }
      Keys.onEscapePressed: root.closeWidget()
      Keys.onPressed: event => {
        if (root.widgetPage !== "screenshot" || !(event.modifiers & Qt.ControlModifier)) return;
        if (event.key === Qt.Key_C) {
          root.copyEditedScreenshot();
          event.accepted = true;
        } else if (event.key === Qt.Key_S) {
          root.saveEditedScreenshot();
          event.accepted = true;
        }
      }
    }
  }

  PanelWindow {
    visible: root.notificationPopupVisible && root.latestNotification !== null
    color: "transparent"
    implicitWidth: 460
    implicitHeight: notificationPopupCard.implicitHeight + 8
    anchors { top: true; right: true }
    margins { top: 18; right: 52 }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-notification-popup"
    Rectangle {
      id: notificationPopupCard
      readonly property bool critical: root.notificationIsCritical(root.latestNotification)
      readonly property color accentColor: root.notificationAccent(root.latestNotification)
      anchors { top: parent.top; left: parent.left; right: parent.right; margins: 4 }
      implicitHeight: notificationPopupContent.implicitHeight + Theme.padLg * 2
      radius: Theme.radiusLg
      color: critical ? root.notificationTintedSurface(Theme.panel, Theme.danger, 0.16) : Theme.panel
      border.color: critical ? Theme.danger : Theme.border
      border.width: critical ? 2 : 1
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.notificationPopupVisible = false
      }
      RowLayout {
        id: notificationPopupContent
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.padLg }
        spacing: Theme.gapMd
        Rectangle {
          Layout.alignment: Qt.AlignTop
          implicitWidth: 54; implicitHeight: 54
          radius: Theme.radiusMd
          color: Qt.rgba(notificationPopupCard.accentColor.r, notificationPopupCard.accentColor.g, notificationPopupCard.accentColor.b, 0.16)
          border.color: Qt.rgba(notificationPopupCard.accentColor.r, notificationPopupCard.accentColor.g, notificationPopupCard.accentColor.b, 0.4)
          border.width: 1
          IconImage {
            anchors.centerIn: parent
            implicitSize: 30
            source: root.latestNotification
              ? Quickshell.iconPath(root.latestNotification.appIcon || "", root.notificationFallbackIcon(root.latestNotification))
              : ""
          }
        }
        ColumnLayout {
          Layout.fillWidth: true
          spacing: 5
          RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapSm
            Text { text: root.latestNotification ? root.latestNotification.appName : ""; color: notificationPopupCard.accentColor; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
            Text { text: root.latestNotification ? root.notificationTimeLabel(root.latestNotification) : ""; color: root.secondaryText; font.family: Theme.fontMono; font.pixelSize: 11 }
          }
          Text { Layout.fillWidth: true; text: root.latestNotification ? root.latestNotification.summary : ""; color: Theme.text; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 16; wrapMode: Text.Wrap }
          Text { visible: text.length > 0; Layout.fillWidth: true; text: root.latestNotification ? root.latestNotification.body : ""; color: Theme.text; opacity: 0.86; font.family: Theme.fontSans; font.pixelSize: 13; lineHeight: 1.15; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: 4; textFormat: Text.PlainText }
          RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gapSm
            visible: root.latestNotification && root.latestNotification.actions.length > 0
            Repeater {
              model: root.latestNotification ? root.latestNotification.actions : []
              Rectangle {
                required property var modelData
                implicitWidth: popupActionLabel.implicitWidth + 24; implicitHeight: 34
                radius: Theme.radiusSm
                color: Qt.rgba(notificationPopupCard.accentColor.r, notificationPopupCard.accentColor.g, notificationPopupCard.accentColor.b, 0.16)
                border.color: Qt.rgba(notificationPopupCard.accentColor.r, notificationPopupCard.accentColor.g, notificationPopupCard.accentColor.b, 0.38)
                Text { id: popupActionLabel; anchors.centerIn: parent; text: parent.modelData.text; color: notificationPopupCard.accentColor; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 12 }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    parent.modelData.invoke();
                    root.notificationPopupVisible = false;
                  }
                }
              }
            }
          }
        }
        Rectangle {
          Layout.alignment: Qt.AlignTop
          implicitWidth: 32; implicitHeight: 32
          radius: Theme.radiusSm
          color: root.hoverSurface
          Text { anchors.centerIn: parent; text: "×"; color: root.secondaryText; font.family: Theme.fontSans; font.pixelSize: 20 }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.notificationPopupVisible = false }
        }
      }
    }
  }

  PanelWindow {
    visible: root.osdVisible
    color: "transparent"
    implicitWidth: 230; implicitHeight: 64
    anchors { bottom: true }
    margins.bottom: 70
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-osd"
    Rectangle {
      anchors.fill: parent; radius: Theme.radiusMd; color: Theme.panel; border.color: Theme.border; border.width: 1
      RowLayout {
        anchors.fill: parent; anchors.margins: 14; spacing: 12
        Text {
          text: root.osdKind === "brightness" ? "󰃠" : (Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio && Pipewire.defaultAudioSink.audio.muted ? "󰝟" : "")
          color: Theme.accent; font.family: Theme.fontIcon; font.pixelSize: 22
        }
        Rectangle {
          Layout.fillWidth: true; Layout.preferredHeight: 8; radius: 4; color: Theme.surface
          Rectangle {
            height: parent.height; radius: parent.radius; color: Theme.accent
            width: parent.width * root.osdValue
          }
        }
      }
    }
  }

  PanelWindow {
    visible: root.toolStatusVisible
    color: "transparent"
    implicitWidth: 330
    implicitHeight: 78
    anchors { bottom: true }
    margins.bottom: 144
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-tool-status"
    Rectangle {
      anchors.fill: parent
      radius: 14
      color: Theme.background
      border.color: root.toolBusy ? Theme.accent : Theme.border
      border.width: 1
      RowLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12
        Text {
          text: root.toolStatusTitle === "Voice to text" ? "󰍬" : "󰄀"
          color: Theme.accent
          font.family: Theme.fontIcon
          font.pixelSize: 24
        }
        ColumnLayout {
          Layout.fillWidth: true
          spacing: 2
          Text { text: root.toolStatusTitle; color: Theme.text; font.family: Theme.fontSans; font.bold: true }
          Text { text: root.toolStatusDetail; color: Theme.muted; font.family: Theme.font; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
        }
      }
    }
  }

  PanelWindow {
    visible: root.notificationHistoryVisible
    focusable: true
    color: "transparent"
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-notification-history"

    MouseArea {
      anchors.fill: parent
      onClicked: mouse => {
        const point = mapToItem(notificationPanel, mouse.x, mouse.y);
        if (point.x < 0 || point.y < 0 || point.x > notificationPanel.width || point.y > notificationPanel.height)
          root.notificationHistoryVisible = false;
      }
    }

    Rectangle {
      id: notificationPanel
      width: Math.min(560, parent.width - 20)
      anchors {
        top: parent.top
        right: parent.right
        bottom: parent.bottom
        topMargin: 18
        rightMargin: 54
        bottomMargin: 18
      }
      radius: Theme.radiusXl; color: Theme.panel; border.color: Theme.border; border.width: 1
      ColumnLayout {
        anchors.fill: parent; anchors.margins: Theme.padLg; spacing: Theme.gapMd
        RowLayout {
          Layout.fillWidth: true
          spacing: Theme.gapSm
          Text { text: "Notifications"; color: Theme.text; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 22 }
          Rectangle {
            implicitWidth: notificationCount.implicitWidth + 16; implicitHeight: 26
            radius: Theme.radiusSm
            color: Theme.accentSoft
            Text { id: notificationCount; anchors.centerIn: parent; text: String(notificationCenter.trackedNotifications.values.length); color: Theme.accent; font.family: Theme.fontMono; font.bold: true; font.pixelSize: 11 }
          }
          Item { Layout.fillWidth: true }
          Rectangle {
            implicitWidth: clearNotificationsLabel.implicitWidth + 24; implicitHeight: 34
            radius: Theme.radiusSm
            color: root.hoverSurface
            Text { id: clearNotificationsLabel; anchors.centerIn: parent; text: "Clear all"; color: Theme.accent; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 12 }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: notificationCenter.clear() }
          }
        }
        ListView {
          id: notificationHistoryList
          Layout.fillWidth: true; Layout.fillHeight: true; spacing: Theme.gapSm; clip: true
          model: notificationCenter.trackedNotifications
          Text {
            anchors.centerIn: parent
            visible: notificationCenter.trackedNotifications.values.length === 0
            text: "󰂚\nYou’re all caught up"
            color: root.faintText
            font.family: Theme.fontIcon
            font.pixelSize: 17
            lineHeight: 1.5
            horizontalAlignment: Text.AlignHCenter
          }
          delegate: Rectangle {
            id: notificationHistoryCard
            required property var modelData
            readonly property bool critical: root.notificationIsCritical(modelData)
            readonly property color accentColor: root.notificationAccent(modelData)
            width: ListView.view.width; height: historyCardContent.implicitHeight + 28
            radius: Theme.radiusMd
            color: critical ? root.notificationTintedSurface(Theme.surface, Theme.danger, 0.14) : Theme.surface
            border.color: critical ? Theme.danger : "transparent"
            border.width: critical ? 1 : 0
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: notificationHistoryCard.modelData.dismiss()
            }
            RowLayout {
              id: historyCardContent
              anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
              spacing: Theme.gapMd
              Rectangle {
                Layout.alignment: Qt.AlignTop
                implicitWidth: 48; implicitHeight: 48
                radius: Theme.radiusMd
                color: Qt.rgba(notificationHistoryCard.accentColor.r, notificationHistoryCard.accentColor.g, notificationHistoryCard.accentColor.b, 0.15)
                IconImage {
                  anchors.centerIn: parent
                  implicitSize: 27
                  source: Quickshell.iconPath(notificationHistoryCard.modelData.appIcon || "", root.notificationFallbackIcon(notificationHistoryCard.modelData))
                }
              }
              ColumnLayout {
                Layout.fillWidth: true
                spacing: 5
                RowLayout {
                  Layout.fillWidth: true
                  spacing: Theme.gapSm
                  Text { text: notificationHistoryCard.modelData.appName; color: notificationHistoryCard.accentColor; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideRight }
                  Text { text: root.notificationTimeLabel(notificationHistoryCard.modelData); color: root.secondaryText; font.family: Theme.fontMono; font.pixelSize: 10 }
                  Rectangle {
                    implicitWidth: 28; implicitHeight: 28; radius: Theme.radiusXs; color: root.hoverSurface
                    Text { anchors.centerIn: parent; text: "×"; color: root.secondaryText; font.family: Theme.fontSans; font.pixelSize: 18 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: notificationHistoryCard.modelData.dismiss() }
                  }
                }
                Text { Layout.fillWidth: true; text: notificationHistoryCard.modelData.summary; color: Theme.text; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 15; wrapMode: Text.Wrap }
                Text { visible: text.length > 0; Layout.fillWidth: true; text: notificationHistoryCard.modelData.body; color: Theme.text; opacity: 0.82; font.family: Theme.fontSans; font.pixelSize: 13; lineHeight: 1.15; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                RowLayout {
                  Layout.fillWidth: true; visible: notificationHistoryCard.modelData.actions.length > 0; spacing: Theme.gapSm
                  Repeater {
                    model: notificationHistoryCard.modelData.actions
                    Rectangle {
                      required property var modelData
                      implicitWidth: historyActionLabel.implicitWidth + 22; implicitHeight: 32; radius: Theme.radiusSm
                      color: Qt.rgba(notificationHistoryCard.accentColor.r, notificationHistoryCard.accentColor.g, notificationHistoryCard.accentColor.b, 0.14)
                      Text { id: historyActionLabel; anchors.centerIn: parent; text: parent.modelData.text; color: notificationHistoryCard.accentColor; font.family: Theme.fontSans; font.bold: true; font.pixelSize: 11 }
                      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.modelData.invoke() }
                    }
                  }
                }
              }
            }
          }
        }
      }
      Keys.onEscapePressed: root.notificationHistoryVisible = false
    }
  }

    KeybindHelpWindow { shell: root }

    LauncherWindow { shell: root }

    PowerMenuWindow { shell: root }
}
