import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs

Item {
  id: widget
  required property var shell
  anchors.fill: parent

  readonly property string tool: shell.calendarTool
  readonly property string todayKey: shell.calendarNowKey.substring(0, 10)
  readonly property int nowMinute: widget.minutesOf(shell.calendarNowKey.substring(11, 16))
  readonly property string day: shell.calendarSelectedDate
  readonly property string tab: shell.calendarTab
  readonly property bool busy: shell.calendarActionRunning
  readonly property var weekDays: {
    const first = widget.weekStart(widget.day);
    const days = [];
    for (let offset = 0; offset < 7; offset++) days.push(widget.shiftKey(first, offset));
    return days;
  }
  property string editingKey: ""
  // Item opened from the hour grid; list rows edit in place instead.
  property string selectedJson: ""
  property bool undatedOpen: false
  property var preview: null
  property string previewError: ""
  property string previewFor: ""
  // A clicked slot fills only the date and time; a missing title is the next
  // step there, not an error.
  readonly property bool needsTitle: widget.previewError === "Title is empty"
  readonly property bool showError: widget.previewError.length > 0 && !widget.needsTitle && shell.calendarQuickDraft.trim().length > 0
  property int overdueCount: 0
  property int undatedCount: 0
  property int todayLanes: 0
  property int weekLanes: 0

  // One spacing scale and one type scale for the whole widget.
  readonly property int s1: 4
  readonly property int s2: 8
  readonly property int s3: 12
  readonly property int s4: 16
  readonly property int s6: 24
  readonly property int textSmall: 12
  readonly property int textMeta: 13
  readonly property int textBody: 15
  readonly property int textHeading: 20
  readonly property int timeColumn: 76
  readonly property int sideWidth: 380
  readonly property int hourHeight: 48
  readonly property int dayStartHour: 9
  readonly property int earliestStartHour: 6
  readonly property int laneHeight: 24
  readonly property int maxLanes: 3
  readonly property int minBlockMinutes: 20

  function fold(text) {
    const map = {"ą": "a", "ć": "c", "ę": "e", "ł": "l", "ń": "n", "ó": "o", "ś": "s", "ź": "z", "ż": "z"};
    return String(text || "").toLowerCase().replace(/[ąćęłńóśźż]/g, c => map[c]);
  }
  function keyOf(item) {
    return String(item.href || item.noteId || item.title) + "|" + (item.recurrenceId || "") + "|" + (item.date || "");
  }
  function dateOf(key) {
    return shell.calendarDateFromKey(key);
  }
  function format(key, pattern) {
    const parsed = widget.dateOf(key);
    return parsed ? Qt.formatDateTime(parsed, pattern) : "";
  }
  function shiftKey(key, days) {
    const parsed = widget.dateOf(key);
    if (!parsed) return "";
    parsed.setDate(parsed.getDate() + days);
    return shell.dateKey(parsed);
  }
  function weekStart(key) {
    const parsed = widget.dateOf(key);
    return parsed ? widget.shiftKey(key, -((parsed.getDay() + 6) % 7)) : key;
  }
  function shiftMonth(key, months) {
    const parsed = widget.dateOf(key);
    if (!parsed) return key;
    const target = new Date(parsed.getFullYear(), parsed.getMonth() + months, 1, 12);
    const last = new Date(target.getFullYear(), target.getMonth() + 1, 0, 12).getDate();
    target.setDate(Math.min(parsed.getDate(), last));
    return shell.dateKey(target);
  }
  // Calendar colors come from other apps; a near-black one (Bespotted) would
  // vanish on this dark panel, so dark colors are lifted until they show.
  function calendarColor(item) {
    const found = (shell.calendarCalendars || []).find(cal => cal.id === item.calendarId);
    if (!found || !found.color) return String(Theme.muted);
    let color = Qt.color(found.color);
    const light = c => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    for (let step = 0; step < 6 && light(color) < 0.35; step++) color = Qt.lighter(color, 1.5);
    return String(color);
  }
  function tint(hex, alpha) {
    const color = Qt.color(hex);
    return Qt.rgba(color.r, color.g, color.b, alpha);
  }
  function minutesOf(clock) {
    const parts = String(clock || "").split(":");
    return parts.length === 2 ? Number(parts[0]) * 60 + Number(parts[1]) : -1;
  }
  function clock(minutes) {
    const value = Math.max(0, Math.min(1439, minutes));
    return String(Math.floor(value / 60)).padStart(2, "0") + ":" + String(value % 60).padStart(2, "0");
  }
  function periodLabel() {
    if (widget.tab === "month") return widget.format(widget.day, "MMMM yyyy");
    if (widget.tab === "week") return widget.format(widget.weekDays[0], "d MMM") + " - " + widget.format(widget.weekDays[6], "d MMM");
    return widget.format(widget.day, "dddd, d MMMM");
  }
  function step(direction) {
    if (widget.tab === "month") shell.selectCalendarDate(widget.shiftMonth(widget.day, direction), true);
    else shell.shiftCalendarSelectedDate(widget.tab === "week" ? 7 * direction : direction);
  }
  function openDay(key, json) {
    shell.selectCalendarDate(key, true);
    shell.calendarTab = "today";
    if (json) widget.select(json);
    else widget.editingKey = "";
  }
  function select(json) {
    const item = JSON.parse(json);
    if (item.note) {
      shell.openCalendarNote(item.noteId);
      return;
    }
    widget.selectedJson = json;
    widget.editingKey = widget.keyOf(item);
  }
  function closeEditor() {
    widget.editingKey = "";
    widget.selectedJson = "";
  }

  // A day split the way the hour grid draws it. Timed events and timed tasks
  // become blocks clipped to this day; all-day events and tasks without a time
  // go to the strip above the grid, so nothing is dropped.
  function dayParts(key, hideCompleted) {
    const timed = [];
    const allDay = [];
    const tasks = [];
    for (const event of shell.calendarEvents) {
      if (event.note || shell.calendarTaskIsGeneral(event) || !shell.calendarItemCovers(event, key)) continue;
      if (hideCompleted && event.completed) continue;
      if (event.task) {
        const start = widget.minutesOf(event.startTime);
        if (start >= 0 && event.date === key) timed.push({item: event, start: start, end: start + 30});
        else tasks.push(event);
        continue;
      }
      if (event.allDay) {
        allDay.push(event);
        continue;
      }
      const startsHere = event.date === key;
      const endsHere = !event.spanEnd || event.spanEnd === key;
      const start = startsHere ? widget.minutesOf(event.startTime) : 0;
      let end = endsHere && event.endTime ? widget.minutesOf(event.endTime) : 1440;
      if (endsHere && !event.endTime) end = start + 60;
      if (end <= start) end = 1440;
      timed.push({item: event, start: Math.max(0, start), end: Math.min(1440, end), before: !startsHere, after: !endsHere});
    }
    const byTitle = (a, b) => String(a.title || "").localeCompare(String(b.title || ""));
    allDay.sort(byTitle);
    tasks.sort((a, b) => Number(Boolean(a.completed)) - Number(Boolean(b.completed)) || byTitle(a, b));
    return {timed: timed, allDay: allDay, tasks: tasks};
  }
  // Overlapping blocks sit side by side. Blocks that overlap directly or via
  // a chain form one group and share its column count, so widths line up.
  // Same rules as layoutDay in Tocano's TimelineLayout.kt.
  function layoutDay(segments) {
    const visualEnd = segment => Math.max(segment.end, segment.start + widget.minBlockMinutes);
    const sorted = segments.slice().sort((a, b) => a.start - b.start || visualEnd(b) - visualEnd(a)
      || String(a.item.title || "").localeCompare(String(b.item.title || "")));
    const result = [];
    let group = [];
    let columnEnds = [];
    let groupEnd = -1;
    const flush = () => {
      for (const entry of group) result.push(Object.assign({}, entry.segment, {column: entry.column, columns: columnEnds.length}));
      group = [];
      columnEnds = [];
    };
    for (const segment of sorted) {
      if (group.length > 0 && segment.start >= groupEnd) flush();
      const end = visualEnd(segment);
      let column = columnEnds.findIndex(columnEnd => columnEnd <= segment.start);
      if (column < 0) {
        column = columnEnds.length;
        columnEnds.push(end);
      } else {
        columnEnds[column] = end;
      }
      group.push({segment: segment, column: column});
      groupEnd = group.length === 1 ? end : Math.max(groupEnd, end);
    }
    if (group.length > 0) flush();
    return result;
  }
  function blockEntries(days, hideCompleted) {
    const blocks = [];
    const strip = [];
    let lanes = 0;
    days.forEach((key, dayIndex) => {
      const parts = widget.dayParts(key, hideCompleted);
      for (const block of widget.layoutDay(parts.timed)) {
        const item = block.item;
        blocks.push({key: widget.keyOf(item) + "@" + key, data: {
          json: JSON.stringify(item),
          key: widget.keyOf(item),
          day: key,
          dayIndex: dayIndex,
          start: block.start,
          end: block.end,
          before: Boolean(block.before),
          column: block.column,
          columns: block.columns,
          title: item.title || "",
          time: item.startTime ? (item.task || !item.endTime || block.before || block.after ? item.startTime : item.startTime + " - " + item.endTime) : "",
          task: Boolean(item.task),
          completed: Boolean(item.completed),
          color: widget.calendarColor(item)
        }});
      }
      const stripItems = parts.allDay.concat(days.length > 1 ? parts.tasks : []);
      const shown = stripItems.length > widget.maxLanes ? stripItems.slice(0, widget.maxLanes - 1) : stripItems;
      shown.forEach((item, lane) => strip.push({key: widget.keyOf(item) + "@" + key, data: {
        json: JSON.stringify(item),
        day: key,
        dayIndex: dayIndex,
        lane: lane,
        title: item.title || "",
        task: Boolean(item.task),
        completed: Boolean(item.completed),
        color: widget.calendarColor(item),
        more: 0
      }}));
      if (shown.length < stripItems.length) {
        strip.push({key: "more@" + key, data: {day: key, dayIndex: dayIndex, lane: shown.length, more: stripItems.length - shown.length}});
      }
      lanes = Math.max(lanes, Math.min(stripItems.length, widget.maxLanes));
    });
    return {blocks: blocks, strip: strip, lanes: lanes};
  }

  // Lists are ListModels updated in place by key, so a refresh only touches
  // the entries whose data changed: no rebuilt delegates, no lost hover, no
  // reset editor, no scroll jump.
  function sync(model, entries) {
    const seen = {};
    const wanted = entries.map(entry => {
      let key = entry.key;
      while (seen[key]) key += "+";
      seen[key] = true;
      return {key: key, json: JSON.stringify(entry.data)};
    });
    const keep = {};
    for (const entry of wanted) keep[entry.key] = true;
    for (let index = model.count - 1; index >= 0; index--) {
      if (!keep[model.get(index).key]) model.remove(index);
    }
    for (let index = 0; index < wanted.length; index++) {
      const entry = wanted[index];
      if (index < model.count && model.get(index).key === entry.key) {
        if (model.get(index).json !== entry.json) model.setProperty(index, "json", entry.json);
        continue;
      }
      let found = -1;
      for (let other = index + 1; other < model.count; other++) {
        if (model.get(other).key === entry.key) { found = other; break; }
      }
      if (found >= 0) {
        model.move(found, index, 1);
        if (model.get(index).json !== entry.json) model.setProperty(index, "json", entry.json);
      } else {
        model.insert(index, {key: entry.key, json: entry.json});
      }
    }
  }
  function rows(items) {
    return items.map(item => ({key: widget.keyOf(item), data: item}));
  }
  function rebuild() {
    const events = shell.calendarEvents;
    if (widget.tab === "today") {
      const overdue = events
        .filter(item => item.task && !item.completed && item.date && item.date < widget.todayKey && !shell.calendarTaskIsGeneral(item))
        .sort((a, b) => a.date.localeCompare(b.date) || String(a.title).localeCompare(String(b.title)));
      const undated = events
        .filter(item => item.task && !item.completed && !item.date)
        .sort((a, b) => String(a.source).localeCompare(String(b.source)) || String(a.title).localeCompare(String(b.title)));
      const grid = widget.blockEntries([widget.day], false);
      widget.overdueCount = overdue.length;
      widget.undatedCount = undated.length;
      widget.todayLanes = grid.lanes;
      widget.sync(todayBlocks, grid.blocks);
      widget.sync(todayStrip, grid.strip);
      widget.sync(overdueModel, widget.rows(overdue));
      widget.sync(tasksModel, widget.rows(widget.dayParts(widget.day, false).tasks));
      widget.sync(notesModel, widget.rows(events.filter(item => item.note && item.date === widget.day)));
      widget.sync(undatedModel, widget.rows(widget.undatedOpen ? undated : []));
    } else if (widget.tab === "week") {
      const grid = widget.blockEntries(widget.weekDays, true);
      widget.weekLanes = grid.lanes;
      widget.sync(weekBlocks, grid.blocks);
      widget.sync(weekStrip, grid.strip);
    } else {
      widget.rebuildMonth();
    }
  }
  function rebuildMonth() {
    const selected = widget.dateOf(widget.day);
    if (!selected) return;
    const first = widget.weekStart(shell.dateKey(new Date(selected.getFullYear(), selected.getMonth(), 1, 12)));
    const cells = [];
    for (let offset = 0; offset < 42; offset++) {
      const key = widget.shiftKey(first, offset);
      const parts = widget.dayParts(key, true);
      const timed = parts.timed.slice().sort((a, b) => a.start - b.start || String(a.item.title).localeCompare(String(b.item.title)))
        .map(segment => ({item: segment.item, time: segment.item.startTime && !segment.before ? segment.item.startTime : ""}));
      const entries = parts.allDay.map(item => ({item: item, time: ""})).concat(timed, parts.tasks.map(item => ({item: item, time: ""})));
      cells.push({key: key, data: {
        key: key,
        number: Number(key.substring(8, 10)),
        inMonth: key.substring(0, 7) === widget.day.substring(0, 7),
        today: key === widget.todayKey,
        selected: key === widget.day,
        items: entries.slice(0, 3).map(entry => ({
          title: entry.item.title || "",
          time: entry.time,
          task: Boolean(entry.item.task),
          completed: Boolean(entry.item.completed),
          color: widget.calendarColor(entry.item)
        })),
        more: Math.max(0, entries.length - 3)
      }});
    }
    widget.sync(monthModel, cells);
  }

  // The quick-add text for a clicked slot, in words the grammar reads back to
  // the same day: dziś/jutro, a weekday for the next six days, else the date.
  function slotText(key, minute) {
    let word = key;
    const ahead = Math.round((widget.dateOf(key) - widget.dateOf(widget.todayKey)) / 86400000);
    if (ahead === 0) word = "dziś";
    else if (ahead === 1) word = "jutro";
    else if (ahead > 1 && ahead < 7) word = ["nd", "pn", "wt", "śr", "czw", "pt", "sb"][widget.dateOf(key).getDay()];
    return word + " " + widget.clock(minute) + "-" + widget.clock(Math.min(minute + 60, 1439)) + " ";
  }
  function addAt(key, minute) {
    widget.closeEditor();
    quickField.text = widget.slotText(key, minute);
    quickField.forceActiveFocus();
    quickField.cursorPosition = quickField.text.length;
  }

  // Same date words as the quick-add grammar in calendar.sh, for the editor's
  // date field. Returns "-" for no date and "" when the text is not a date.
  function parseDay(text) {
    const word = widget.fold(text).trim();
    if (word === "" || word === "-" || word === "none") return "-";
    const relative = {dzis: 0, today: 0, jutro: 1, tomorrow: 1, pojutrze: 2};
    if (relative[word] !== undefined) return widget.shiftKey(widget.todayKey, relative[word]);
    const weekdays = {pn: 1, wt: 2, sr: 3, czw: 4, pt: 5, sb: 6, nd: 0, mon: 1, tue: 2, wed: 3, thu: 4, fri: 5, sat: 6, sun: 0};
    if (weekdays[word] !== undefined) {
      const today = widget.dateOf(widget.todayKey);
      return widget.shiftKey(widget.todayKey, ((weekdays[word] - today.getDay() + 6) % 7) + 1);
    }
    if (/^\d{4}-\d{2}-\d{2}$/.test(word)) return widget.dateOf(word) ? word : "";
    const match = word.match(/^(\d{1,2})\.(\d{1,2})(?:\.(\d{4}))?$/);
    if (!match) return "";
    const year = match[3] ? Number(match[3]) : Number(widget.todayKey.substring(0, 4));
    let key = year + "-" + String(match[2]).padStart(2, "0") + "-" + String(match[1]).padStart(2, "0");
    if (!widget.dateOf(key)) return "";
    if (!match[3] && key < widget.todayKey) key = (year + 1) + key.substring(4);
    return key;
  }

  function requestPreview() {
    const text = shell.calendarQuickDraft.trim();
    if (text.length === 0) {
      widget.preview = null;
      widget.previewError = "";
      return;
    }
    if (parseProcess.running) {
      parseProcess.queued = true;
      return;
    }
    widget.previewFor = text;
    parseProcess.exec([widget.tool, "parse", text]);
  }
  function submitQuick() {
    const text = shell.calendarQuickDraft.trim();
    if (text.length === 0 || widget.busy) return;
    if (widget.previewFor === text && widget.previewError.length > 0) return;
    shell.runCalendarAction([widget.tool, "add", text]);
  }
  function moveTask(item, key) {
    if (!widget.busy) shell.runCalendarAction([widget.tool, "edit-overall-task", item.href, key, item.title]);
  }
  function handleKey(event) {
    const control = event.modifiers & Qt.ControlModifier;
    const alt = event.modifiers & Qt.AltModifier;
    const tabs = {[Qt.Key_1]: "today", [Qt.Key_2]: "week", [Qt.Key_3]: "month"};
    if (control && tabs[event.key]) {
      shell.calendarTab = tabs[event.key];
    } else if (alt && event.key === Qt.Key_Left) {
      widget.step(-1);
    } else if (alt && event.key === Qt.Key_Right) {
      widget.step(1);
    } else if (control && event.key === Qt.Key_Z && shell.calendarQuickDraft.length === 0) {
      shell.undoCalendarChange();
    } else if (event.key === Qt.Key_Escape && widget.editingKey.length > 0) {
      widget.closeEditor();
    } else {
      return;
    }
    event.accepted = true;
  }

  property var debugRow: null
  Connections {
    target: widget.shell
    function onCalendarDebugChanged() {
      const cmd = widget.shell.calendarDebug.split("#")[0];
      const verb = cmd.split(":")[0];
      const arg = cmd.slice(verb.length + 1);
      if (verb === "select") {
        const found = widget.shell.calendarEvents.find(event => event.title === arg);
        console.log("CALDEBUG select", JSON.stringify(found));
        if (found) widget.select(JSON.stringify(found));
      } else if (verb === "clear" && widget.debugRow) {
        widget.debugRow.debugClear();
      } else if (verb === "save" && widget.debugRow) {
        widget.debugRow.save();
      }
    }
  }
  ListModel { id: todayBlocks }
  ListModel { id: todayStrip }
  ListModel { id: weekBlocks }
  ListModel { id: weekStrip }
  ListModel { id: overdueModel }
  ListModel { id: tasksModel }
  ListModel { id: notesModel }
  ListModel { id: undatedModel }
  ListModel { id: monthModel }

  Process {
    id: parseProcess
    property bool queued: false
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const payload = JSON.parse(text);
          widget.preview = payload.ok === false ? null : payload;
          widget.previewError = payload.ok === false ? (payload.error || "Could not read this") : "";
        } catch (error) {
          widget.preview = null;
          widget.previewError = "";
        }
      }
    }
    onExited: {
      if (parseProcess.queued) {
        parseProcess.queued = false;
        widget.requestPreview();
      }
    }
  }
  Timer {
    id: parseTimer
    interval: 200
    onTriggered: widget.requestPreview()
  }
  Connections {
    target: widget.shell
    function onCalendarQuickDraftChanged() {
      if (widget.shell.calendarQuickDraft.trim().length === 0) {
        widget.preview = null;
        widget.previewError = "";
      }
      parseTimer.restart();
    }
    function onCalendarEventsChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarCalendarsChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarNowKeyChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarSelectedDateChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarTabChanged() { Qt.callLater(widget.rebuild); }
  }
  onUndatedOpenChanged: Qt.callLater(widget.rebuild)
  Component.onCompleted: {
    widget.rebuild();
    Qt.callLater(() => quickField.forceActiveFocus());
  }
  Keys.onPressed: event => widget.handleKey(event)

  component Label: Text {
    color: Theme.text
    font.family: Theme.fontSans
    font.pixelSize: widget.textBody
  }

  component Button: Rectangle {
    id: button
    property string label: ""
    property bool active: false
    property bool enabledButton: true
    property bool quiet: false
    signal clicked()
    implicitWidth: buttonText.implicitWidth + 2 * widget.s3
    implicitHeight: 32
    radius: 8
    color: active ? Theme.accent : (buttonMouse.containsMouse && enabledButton ? widget.shell.hoverSurface : (quiet ? "transparent" : widget.shell.hoverSurface))
    opacity: enabledButton ? 1 : 0.4
    Text {
      id: buttonText
      anchors.centerIn: parent
      text: button.label
      color: button.active ? Theme.background : Theme.text
      font.family: Theme.fontSans
      font.pixelSize: widget.textMeta
      font.weight: button.active ? Font.DemiBold : Font.Normal
    }
    MouseArea {
      id: buttonMouse
      anchors.fill: parent
      hoverEnabled: true
      enabled: button.enabledButton
      cursorShape: Qt.PointingHandCursor
      onClicked: button.clicked()
    }
  }

  component Field: TextField {
    implicitHeight: 36
    leftPadding: widget.s3
    rightPadding: widget.s3
    color: Theme.text
    placeholderTextColor: Theme.muted
    font.family: Theme.fontSans
    font.pixelSize: widget.textMeta + 1
    cursorDelegate: widget.shell.themedCursor
    selectionColor: Theme.accent
    selectedTextColor: Theme.background
    selectByMouse: true
    background: Rectangle {
      radius: 8
      color: widget.shell.hoverSurface
      border.color: parent.activeFocus ? Theme.accent : "transparent"
      border.width: 1
    }
  }

  component Section: Text {
    Layout.fillWidth: true
    Layout.topMargin: widget.s6
    Layout.bottomMargin: widget.s1
    Layout.leftMargin: widget.s2
    color: Theme.muted
    font.family: Theme.fontSans
    font.pixelSize: widget.textSmall
    font.weight: Font.DemiBold
    font.letterSpacing: 0.8
  }

  component Dot: Rectangle {
    property bool ring: false
    property color tint: Theme.muted
    implicitWidth: 8
    implicitHeight: 8
    radius: 4
    color: ring ? "transparent" : tint
    border.color: tint
    border.width: ring ? 1.5 : 0
  }

  component Check: Rectangle {
    id: checkBox
    property var item: ({})
    property bool overdue: false
    readonly property bool canTick: Boolean(item.href) && !item.readOnly && !item.completed
    implicitWidth: 16
    implicitHeight: 16
    radius: 8
    color: item.completed ? Theme.success : (checkMouse.containsMouse ? Theme.accentSoft : "transparent")
    border.color: item.completed ? Theme.success : (overdue ? Theme.danger : widget.shell.secondaryText)
    border.width: 1.5
    Text {
      anchors.centerIn: parent
      visible: Boolean(checkBox.item.completed)
      text: "✓"
      color: Theme.background
      font.pixelSize: 11
      font.bold: true
    }
    MouseArea {
      id: checkMouse
      anchors.fill: parent
      anchors.margins: -6
      hoverEnabled: true
      enabled: checkBox.canTick
      cursorShape: Qt.PointingHandCursor
      onClicked: widget.shell.completeCalendarTask(checkBox.item.href)
    }
  }

  // A list row for the side panel: when, check box, title (wrapped) and its
  // list underneath. Opens its editor in place.
  component ItemRow: ColumnLayout {
    id: row
    required property string json
    property bool overdue: false
    readonly property var item: JSON.parse(json)
    readonly property string rowKey: widget.keyOf(item)
    readonly property bool editing: widget.editingKey === rowKey
    readonly property bool editable: Boolean(item.href) && !item.readOnly && item.source !== "Obsidian"
    readonly property var repeats: ["none", "daily", "weekly", "monthly", "yearly"]
    property string repeatValue: "none"
    Layout.fillWidth: true
    spacing: 0
    Component.onCompleted: if (row.editing) row.fillEditor()
    onEditingChanged: if (row.editing) row.fillEditor()
    onRowKeyChanged: if (row.editing) row.fillEditor()

    function fillEditor() {
      titleField.text = item.title || "";
      dateField.text = item.date || "";
      startField.text = item.task || item.allDay ? "" : (item.startTime || "");
      endField.text = item.task || item.allDay ? "" : (item.endTime || "");
      row.repeatValue = item.repeat || "none";
      editError.text = "";
      if (row.editable) Qt.callLater(() => titleField.forceActiveFocus());
    }
    function debugClear() {
      console.log("CALDEBUG fields before clear", startField.text, endField.text);
      startField.text = "";
      endField.text = "";
    }
    function toggleEditor() {
      if (item.note) {
        widget.shell.openCalendarNote(item.noteId);
        return;
      }
      widget.selectedJson = "";
      widget.editingKey = row.editing ? "" : row.rowKey;
    }
    function save() {
      const title = titleField.text.trim();
      const key = widget.parseDay(dateField.text);
      if (title.length === 0) { editError.text = "Title is empty"; return; }
      if (key === "") { editError.text = "Date: use 2026-12-08, 8.12, jutro, pt"; return; }
      const args = [widget.tool];
      if (item.task) {
        args.push("edit-overall-task");
        if (row.repeatValue !== (item.repeat || "none")) args.push("--repeat=" + row.repeatValue);
        args.push(item.href, key, title);
      } else {
        if (key === "-") { editError.text = "An event needs a date"; return; }
        const start = startField.text.trim();
        const end = endField.text.trim();
        if ((start && !/^\d{1,2}:\d{2}$/.test(start)) || (end && !/^\d{1,2}:\d{2}$/.test(end)) || (end && !start)) {
          editError.text = "Time: use 9:30, or leave both empty for all day";
          return;
        }
        args.push("edit-event");
        if (row.repeatValue !== (item.repeat || "none")) args.push("--repeat=" + row.repeatValue);
        if (item.recurring && item.recurrenceId) args.push("--occurrence=" + item.recurrenceId);
        args.push(item.href, key, title);
        if (start) args.push(start.padStart(5, "0"));
        if (end) args.push(end.padStart(5, "0"));
      }
      console.log("CALDEBUG save args", JSON.stringify(args));
      widget.closeEditor();
      widget.shell.runCalendarAction(args);
    }
    function remove(occurrenceOnly) {
      const args = [widget.tool, "delete-item"];
      if (occurrenceOnly && item.recurrenceId) args.push("--occurrence=" + item.recurrenceId);
      args.push(item.href);
      widget.closeEditor();
      widget.shell.runCalendarAction(args);
    }

    Rectangle {
      Layout.fillWidth: true
      implicitHeight: Math.max(36, rowText.implicitHeight + 2 * widget.s2)
      radius: 8
      color: row.editing || rowMouse.containsMouse ? widget.shell.hoverSurface : "transparent"

      MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.toggleEditor()
      }
      Text {
        x: widget.s2
        y: widget.s2 + 1
        width: widget.timeColumn - widget.s2
        text: row.overdue ? widget.format(row.item.date, "d MMM")
          : (row.item.task || row.item.note ? "" : (row.item.allDay ? "All day" : (row.item.startTime || "")))
        color: row.overdue ? Theme.danger : widget.shell.secondaryText
        font.family: Theme.fontSans
        font.pixelSize: widget.textMeta
        elide: Text.ElideRight
      }
      Check {
        x: widget.timeColumn
        y: widget.s2 + 2
        visible: Boolean(row.item.task)
        item: row.item
        overdue: row.overdue
      }
      Text {
        visible: Boolean(row.item.note)
        x: widget.timeColumn
        y: widget.s2
        text: "✎"
        color: Theme.accent
        font.pixelSize: widget.textBody
      }
      Column {
        id: rowText
        x: widget.timeColumn + 16 + widget.s3
        y: widget.s2
        width: parent.width - x - widget.s2
        spacing: 2
        Text {
          width: parent.width
          text: row.item.title || ""
          wrapMode: Text.Wrap
          color: row.item.completed ? Theme.muted : Theme.text
          font.strikeout: Boolean(row.item.completed)
          font.family: Theme.fontSans
          font.pixelSize: widget.textBody - 1
        }
        Row {
          spacing: widget.s1 + 2
          Dot {
            anchors.verticalCenter: parent.verticalCenter
            visible: !row.item.note
            tint: widget.calendarColor(row.item)
            ring: Boolean(row.item.task)
          }
          Text {
            text: (row.item.note ? String(row.item.source || "Note").split("/").pop() : (row.item.source || ""))
              + (row.item.recurring ? " ↻" : "") + (row.item.readOnly ? "  " : "")
            color: widget.shell.secondaryText
            font.family: Theme.fontSans
            font.pixelSize: widget.textSmall
          }
        }
      }
    }

    Item {
      visible: row.editing
      Layout.fillWidth: true
      implicitHeight: editColumn.implicitHeight + 2 * widget.s3

      ColumnLayout {
        id: editColumn
        x: widget.s2
        y: widget.s3
        width: parent.width - 2 * widget.s2
        spacing: widget.s2

        Text {
          visible: !row.editable
          Layout.fillWidth: true
          text: row.item.source === "Obsidian" ? "From an Obsidian file: edit it in Obsidian." : (row.item.source || "This calendar") + " is read-only."
          color: widget.shell.secondaryText
          font.family: Theme.fontSans
          font.pixelSize: widget.textMeta
          wrapMode: Text.Wrap
        }
        Field {
          id: titleField
          visible: row.editable
          Layout.fillWidth: true
          placeholderText: "Title"
          Keys.onReturnPressed: row.save()
          Keys.onEnterPressed: row.save()
        }
        Flow {
          visible: row.editable
          Layout.fillWidth: true
          spacing: widget.s2
          Field {
            id: dateField
            width: 150
            placeholderText: row.item.task ? "Date, empty = none" : "Date"
            Keys.onReturnPressed: row.save()
            Keys.onEnterPressed: row.save()
          }
          Field {
            id: startField
            visible: !row.item.task
            width: 80
            placeholderText: "Start"
            Keys.onReturnPressed: row.save()
            Keys.onEnterPressed: row.save()
          }
          Field {
            id: endField
            visible: !row.item.task
            width: 80
            placeholderText: "End"
            Keys.onReturnPressed: row.save()
            Keys.onEnterPressed: row.save()
          }
          Button {
            label: row.repeatValue === "none" ? "No repeat" : "Repeats " + row.repeatValue
            enabledButton: row.repeatValue !== "custom"
            onClicked: row.repeatValue = row.repeats[(row.repeats.indexOf(row.repeatValue) + 1) % row.repeats.length]
          }
        }
        Text {
          id: editError
          visible: text.length > 0
          Layout.fillWidth: true
          wrapMode: Text.Wrap
          color: Theme.danger
          font.family: Theme.fontSans
          font.pixelSize: widget.textMeta
        }
        Flow {
          Layout.fillWidth: true
          spacing: widget.s2
          Button {
            visible: row.editable
            label: "Save"
            active: true
            enabledButton: !widget.busy
            onClicked: row.save()
          }
          Button {
            visible: row.editable && Boolean(row.item.task) && !row.item.recurring && !row.item.completed
            label: "Tomorrow"
            enabledButton: !widget.busy
            onClicked: { widget.closeEditor(); widget.moveTask(row.item, widget.shiftKey(widget.todayKey, 1)); }
          }
          Button {
            visible: row.editable && Boolean(row.item.task) && !row.item.recurring && !row.item.completed && Boolean(row.item.date)
            label: "No date"
            enabledButton: !widget.busy
            onClicked: { widget.closeEditor(); widget.moveTask(row.item, "-"); }
          }
          Button {
            visible: row.editable && Boolean(row.item.recurring) && !row.item.task
            label: "Delete this day"
            quiet: true
            enabledButton: !widget.busy
            onClicked: row.remove(true)
          }
          Button {
            visible: row.editable
            label: row.item.recurring && !row.item.task ? "Delete series" : "Delete"
            quiet: true
            enabledButton: !widget.busy
            onClicked: row.remove(false)
          }
          Button {
            label: "Close"
            quiet: true
            onClicked: widget.closeEditor()
          }
        }
      }
    }
  }

  // Hour grid shared by Today (one day) and Week (seven): hour axis on the
  // left, an all-day strip on top, blocks placed by start and length,
  // overlapping blocks side by side, a now line, click empty space to add.
  component HourGrid: ColumnLayout {
    id: grid
    property var days: []
    property ListModel blocks
    property ListModel strip
    property int lanes: 0
    property bool headers: false
    readonly property int gutter: 52
    readonly property real columnWidth: (width - gutter) / Math.max(1, days.length)
    readonly property string firstDay: days.length > 0 ? days[0] : ""
    // 9:00 to 24:00 fills the view; the night is there above, by scrolling.
    readonly property real hourHeight: Math.max(widget.hourHeight, flick.height / (24 - widget.dayStartHour))
    property bool userScrolled: false
    spacing: 0

    // Opens at 9:00, or earlier when something visible starts before it,
    // but never above 6:00. Later data refreshes leave the scroll alone.
    function scrollToStart() {
      let minute = widget.dayStartHour * 60;
      for (let index = 0; index < grid.blocks.count; index++) {
        const block = JSON.parse(grid.blocks.get(index).json);
        if (!block.before) minute = Math.min(minute, block.start - 30);
      }
      minute = Math.max(widget.earliestStartHour * 60, Math.floor(minute / 30) * 30);
      flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, minute / 60 * grid.hourHeight));
    }
    function rescroll() {
      if (!grid.userScrolled) Qt.callLater(grid.scrollToStart);
    }
    onFirstDayChanged: {
      grid.userScrolled = false;
      grid.rescroll();
    }
    onHourHeightChanged: grid.rescroll()
    Component.onCompleted: grid.rescroll()
    Connections {
      target: grid.blocks
      function onCountChanged() { grid.rescroll(); }
    }

    Item {
      visible: grid.headers
      Layout.fillWidth: true
      Layout.preferredHeight: grid.headers ? 52 : 0
      Repeater {
        model: grid.days
        delegate: Rectangle {
          required property string modelData
          required property int index
          readonly property bool isToday: modelData === widget.todayKey
          x: grid.gutter + index * grid.columnWidth
          width: grid.columnWidth
          height: 48
          radius: 8
          color: headMouse.containsMouse ? widget.shell.hoverSurface : "transparent"
          Row {
            anchors.left: parent.left
            anchors.leftMargin: widget.s2
            anchors.verticalCenter: parent.verticalCenter
            spacing: widget.s2
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: widget.format(modelData, "ddd").toUpperCase()
              color: isToday ? Theme.accent : Theme.muted
              font.family: Theme.fontSans
              font.pixelSize: widget.textSmall
              font.weight: Font.DemiBold
              font.letterSpacing: 0.8
            }
            Rectangle {
              width: 30
              height: 30
              radius: 15
              color: isToday ? Theme.accent : "transparent"
              Text {
                id: dayNumber
                anchors.centerIn: parent
                text: Number(modelData.substring(8, 10))
                color: isToday ? Theme.background : Theme.text
                font.family: Theme.fontSans
                font.pixelSize: widget.textBody + 1
                font.weight: Font.DemiBold
              }
            }
          }
          MouseArea {
            id: headMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: widget.openDay(modelData)
          }
        }
      }
    }

    Item {
      visible: grid.lanes > 0
      Layout.fillWidth: true
      Layout.preferredHeight: grid.lanes > 0 ? grid.lanes * widget.laneHeight + widget.s2 : 0
      Text {
        width: grid.gutter - widget.s2
        y: 4
        horizontalAlignment: Text.AlignRight
        text: "all day"
        color: Theme.muted
        font.family: Theme.fontSans
        font.pixelSize: widget.textSmall - 1
      }
      Repeater {
        model: grid.strip
        delegate: Rectangle {
          id: chip
          required property string json
          readonly property var info: JSON.parse(json)
          x: grid.gutter + info.dayIndex * grid.columnWidth + 2
          y: info.lane * widget.laneHeight
          width: grid.columnWidth - 4
          height: widget.laneHeight - 2
          radius: 5
          color: info.more > 0 ? (chipMouse.containsMouse ? widget.shell.hoverSurface : "transparent")
            : widget.tint(info.color, chipMouse.containsMouse ? 0.32 : 0.2)
          Row {
            anchors.left: parent.left
            anchors.leftMargin: widget.s2
            anchors.right: parent.right
            anchors.rightMargin: widget.s1
            anchors.verticalCenter: parent.verticalCenter
            spacing: widget.s1 + 2
            Check {
              visible: chip.info.more === 0 && chip.info.task
              anchors.verticalCenter: parent.verticalCenter
              width: 12
              height: 12
              radius: 6
              item: chip.info.more === 0 && chip.info.json ? JSON.parse(chip.info.json) : ({})
            }
            Text {
              width: parent.width - (chip.info.task ? 18 : 0)
              text: chip.info.more > 0 ? "+" + chip.info.more + " more" : chip.info.title
              elide: Text.ElideRight
              color: chip.info.more > 0 ? widget.shell.secondaryText : (chip.info.completed ? Theme.muted : Theme.text)
              font.strikeout: Boolean(chip.info.completed)
              font.family: Theme.fontSans
              font.pixelSize: widget.textSmall
            }
          }
          MouseArea {
            id: chipMouse
            anchors.fill: parent
            anchors.leftMargin: chip.info.task ? 22 : 0
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.info.more > 0 ? widget.openDay(chip.info.day) : (grid.days.length > 1 ? widget.openDay(chip.info.day, chip.info.json) : widget.select(chip.info.json))
          }
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: 1
      color: widget.shell.hoverSurface
    }

    Flickable {
      id: flick
      Layout.fillWidth: true
      Layout.fillHeight: true
      contentWidth: width
      contentHeight: 24 * grid.hourHeight + widget.s2
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      onMovementStarted: grid.userScrolled = true
      ScrollBar.vertical: ScrollBar {}

      Repeater {
        model: 24
        delegate: Item {
          required property int index
          y: index * grid.hourHeight
          width: flick.width
          height: grid.hourHeight
          Rectangle {
            x: grid.gutter
            width: parent.width - grid.gutter
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
          }
          Text {
            // Hidden while the now label sits on it.
            visible: index > 0 && (grid.days.indexOf(widget.todayKey) < 0 || Math.abs(widget.nowMinute - index * 60) > 14)
            width: grid.gutter - widget.s2
            y: -7
            horizontalAlignment: Text.AlignRight
            text: String(index).padStart(2, "0") + ":00"
            color: Theme.muted
            font.family: Theme.fontSans
            font.pixelSize: widget.textSmall - 1
          }
        }
      }
      Repeater {
        model: grid.days.length > 1 ? grid.days.length : 0
        delegate: Rectangle {
          required property int index
          x: grid.gutter + index * grid.columnWidth
          width: 1
          height: flick.contentHeight
          color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
        }
      }
      MouseArea {
        anchors.fill: parent
        anchors.leftMargin: grid.gutter
        cursorShape: Qt.CrossCursor
        onClicked: mouse => {
          const index = Math.max(0, Math.min(grid.days.length - 1, Math.floor(mouse.x / grid.columnWidth)));
          widget.addAt(grid.days[index], Math.floor(mouse.y / grid.hourHeight * 2) * 30);
        }
      }
      Repeater {
        model: grid.blocks
        delegate: Rectangle {
          id: block
          required property string json
          readonly property var info: JSON.parse(json)
          readonly property real slot: (grid.columnWidth - 6) / info.columns
          readonly property bool selected: widget.editingKey === info.key
          readonly property bool tight: height < 36
          x: grid.gutter + info.dayIndex * grid.columnWidth + 3 + info.column * slot
          y: info.start / 60 * grid.hourHeight + 1
          width: slot - 2
          height: Math.max(info.end - info.start, widget.minBlockMinutes) / 60 * grid.hourHeight - 2
          radius: 5
          clip: true
          color: widget.tint(info.color, blockMouse.containsMouse || selected ? 0.36 : 0.22)
          border.color: selected ? Theme.accent : "transparent"
          border.width: selected ? 1.5 : 0
          opacity: info.completed ? 0.55 : 1

          Rectangle {
            width: 3
            height: parent.height
            color: block.info.color
          }
          MouseArea {
            id: blockMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: grid.days.length > 1 ? widget.openDay(block.info.day, block.info.json) : widget.select(block.info.json)
          }
          Check {
            id: blockCheck
            visible: block.info.task
            x: widget.s2 + 2
            y: block.tight ? (block.height - height) / 2 : widget.s1 + 1
            width: 13
            height: 13
            radius: 6.5
            item: JSON.parse(block.info.json)
          }
          Column {
            x: widget.s2 + 2 + (block.info.task ? 18 : 0)
            y: block.tight ? (block.height - implicitHeight) / 2 : widget.s1
            width: parent.width - x - widget.s1
            spacing: 0
            Text {
              width: parent.width
              text: block.tight && block.info.time ? block.info.time.split(" ")[0] + "  " + block.info.title : block.info.title
              wrapMode: block.tight ? Text.NoWrap : Text.Wrap
              maximumLineCount: Math.max(1, Math.floor((block.height - 20) / 16))
              elide: Text.ElideRight
              color: Theme.text
              font.strikeout: block.info.completed
              font.family: Theme.fontSans
              font.pixelSize: widget.textSmall + (grid.days.length > 1 ? 0 : 1)
              font.weight: Font.Medium
            }
            Text {
              visible: !block.tight && block.info.time.length > 0 && block.height >= 40
              text: block.info.time
              color: widget.shell.secondaryText
              font.family: Theme.fontSans
              font.pixelSize: widget.textSmall - 1
            }
          }
        }
      }
      Item {
        readonly property int dayIndex: grid.days.indexOf(widget.todayKey)
        visible: dayIndex >= 0
        y: widget.nowMinute / 60 * grid.hourHeight
        width: flick.width
        Text {
          width: grid.gutter - widget.s2
          y: -8
          horizontalAlignment: Text.AlignRight
          text: widget.clock(widget.nowMinute)
          color: Theme.danger
          font.family: Theme.fontSans
          font.pixelSize: widget.textSmall - 1
          font.weight: Font.DemiBold
        }
        Rectangle {
          x: grid.gutter
          width: parent.width - grid.gutter
          height: 1
          color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.35)
        }
        Rectangle {
          x: grid.gutter + Math.max(0, parent.dayIndex) * grid.columnWidth
          width: grid.columnWidth
          height: 2
          y: -0.5
          color: Theme.danger
        }
        Rectangle {
          x: grid.gutter + Math.max(0, parent.dayIndex) * grid.columnWidth - 4
          y: -4
          width: 9
          height: 9
          radius: 4.5
          color: Theme.danger
        }
      }
    }
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: widget.s4

    RowLayout {
      Layout.fillWidth: true
      spacing: widget.s2

      Row {
        spacing: 2
        Repeater {
          model: [{id: "today", label: "Today"}, {id: "week", label: "Week"}, {id: "month", label: "Month"}]
          delegate: Button {
            required property var modelData
            label: modelData.label
            active: widget.tab === modelData.id
            quiet: true
            onClicked: shell.calendarTab = modelData.id
          }
        }
      }
      Item { Layout.preferredWidth: widget.s4 }
      Button { label: "‹"; quiet: true; onClicked: widget.step(-1) }
      Button { label: "›"; quiet: true; onClicked: widget.step(1) }
      Label {
        Layout.leftMargin: widget.s2
        text: widget.periodLabel()
        font.pixelSize: widget.textHeading
        font.weight: Font.DemiBold
      }
      Button {
        visible: widget.day !== widget.todayKey
        Layout.leftMargin: widget.s2
        label: "Back to today"
        quiet: true
        onClicked: shell.selectCalendarDate(widget.todayKey, true)
      }
      Item { Layout.fillWidth: true }
      Button {
        label: "Undo"
        quiet: true
        enabledButton: shell.calendarCanUndo && !widget.busy
        onClicked: shell.undoCalendarChange()
      }
      Button { label: "×"; quiet: true; onClicked: shell.closeWidget() }
    }

    Text {
      visible: text.length > 0
      Layout.fillWidth: true
      text: shell.calendarStatusText()
      color: shell.calendarStale ? Theme.warning : Theme.danger
      font.family: Theme.fontSans
      font.pixelSize: widget.textMeta
      wrapMode: Text.Wrap
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.maximumWidth: 860
      spacing: widget.s1

      Field {
        id: quickField
        Layout.fillWidth: true
        implicitHeight: 44
        font.pixelSize: widget.textBody
        text: shell.calendarQuickDraft
        placeholderText: "Add: jutro 15:00 kolos PP #tasks   ·   pt 20:00-21:00 wspinaczka   ·   n: note"
        onTextChanged: if (shell.calendarQuickDraft !== text) shell.calendarQuickDraft = text
        Keys.onReturnPressed: widget.submitQuick()
        Keys.onEnterPressed: widget.submitQuick()
        Keys.onPressed: event => widget.handleKey(event)
      }
      // Always takes one line, so typing never moves the grid below.
      Text {
        Layout.fillWidth: true
        Layout.leftMargin: widget.s3
        Layout.preferredHeight: 18
        text: {
          if (shell.calendarQuickDraft.trim().length === 0) return shell.calendarQuickNotice ? "Added: " + shell.calendarQuickNotice : "Tip: click an empty spot in the grid to add at that time";
          if (widget.needsTitle) return "Type a title, then Enter to save";
          if (widget.previewError) return widget.previewError;
          const warnings = widget.preview && widget.preview.warnings.length > 0 ? "   ·   " + widget.preview.warnings.join("   ·   ") : "";
          return widget.preview ? widget.preview.preview + warnings + "   ·   Enter to save" : "";
        }
        color: widget.showError ? Theme.danger
          : (widget.preview && widget.preview.warnings.length > 0 && shell.calendarQuickDraft.trim().length > 0 ? Theme.warning
          : (shell.calendarQuickDraft.trim().length === 0 && !shell.calendarQuickNotice ? Theme.muted : widget.shell.secondaryText))
        font.family: Theme.fontSans
        font.pixelSize: widget.textMeta
        elide: Text.ElideRight
      }
    }

    RowLayout {
      visible: widget.tab === "today"
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: widget.s6

      HourGrid {
        Layout.fillWidth: true
        Layout.fillHeight: true
        days: [widget.day]
        blocks: todayBlocks
        strip: todayStrip
        lanes: widget.todayLanes
      }

      ScrollView {
        id: sideScroll
        Layout.preferredWidth: widget.sideWidth
        Layout.fillHeight: true
        contentWidth: availableWidth
        clip: true

        ColumnLayout {
          width: sideScroll.availableWidth
          spacing: 2

          Loader {
            Layout.fillWidth: true
            Layout.bottomMargin: widget.s2
            active: widget.selectedJson.length > 0 && widget.editingKey.length > 0
            visible: active
            sourceComponent: Rectangle {
              implicitHeight: selectedRow.implicitHeight + 2
              radius: 10
              color: "transparent"
              border.color: Theme.accent
              border.width: 1
              ItemRow {
                id: selectedRow
                Component.onCompleted: widget.debugRow = selectedRow
                x: 1
                y: 1
                width: parent.width - 2
                json: widget.selectedJson
              }
            }
          }

          Section {
            visible: widget.overdueCount > 0
            Layout.topMargin: 0
            text: "OVERDUE  " + widget.overdueCount
            color: Theme.danger
          }
          Repeater {
            model: overdueModel
            delegate: ItemRow { overdue: true }
          }

          Section {
            visible: tasksModel.count > 0
            Layout.topMargin: widget.overdueCount > 0 ? widget.s6 : 0
            text: "TASKS  " + tasksModel.count
          }
          Repeater {
            model: tasksModel
            delegate: ItemRow {}
          }

          Section {
            visible: notesModel.count > 0
            text: "NOTES"
          }
          Repeater {
            model: notesModel
            delegate: ItemRow {}
          }

          Section {
            Layout.topMargin: widget.overdueCount > 0 || tasksModel.count > 0 || notesModel.count > 0 ? widget.s6 : 0
            text: "NO DATE  " + widget.undatedCount + "   " + (widget.undatedOpen ? "▾" : "▸")
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: widget.undatedOpen = !widget.undatedOpen
            }
          }
          Repeater {
            model: undatedModel
            delegate: ItemRow {}
          }
          Item { Layout.preferredHeight: widget.s6 }
        }
      }
    }

    HourGrid {
      visible: widget.tab === "week"
      Layout.fillWidth: true
      Layout.fillHeight: true
      days: widget.weekDays
      blocks: weekBlocks
      strip: weekStrip
      lanes: widget.weekLanes
      headers: true
    }

    ColumnLayout {
      visible: widget.tab === "month"
      Layout.fillHeight: true
      Layout.fillWidth: true
      spacing: widget.s2

      RowLayout {
        Layout.fillWidth: true
        spacing: 0
        Repeater {
          model: ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
          delegate: Text {
            required property string modelData
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            leftPadding: widget.s2
            text: modelData
            color: Theme.muted
            font.family: Theme.fontSans
            font.pixelSize: widget.textSmall
            font.weight: Font.DemiBold
            font.letterSpacing: 0.8
          }
        }
      }

      Rectangle {
        Layout.fillHeight: true
        Layout.fillWidth: true
        color: widget.shell.hoverSurface
        radius: 8
        clip: true

        GridLayout {
          anchors.fill: parent
          columns: 7
          rowSpacing: 1
          columnSpacing: 1

          Repeater {
            model: monthModel
            delegate: Rectangle {
              id: cell
              required property string json
              readonly property var info: JSON.parse(json)
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.preferredHeight: 1
              color: cellMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
                : (cell.info.selected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12) : Theme.background)

              MouseArea {
                id: cellMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: widget.openDay(cell.info.key)
              }
              ColumnLayout {
                anchors.fill: parent
                anchors.margins: widget.s2
                spacing: 2
                opacity: cell.info.inMonth ? 1 : 0.45

                Rectangle {
                  Layout.preferredWidth: 26
                  Layout.preferredHeight: 26
                  radius: 13
                  color: cell.info.today ? Theme.accent : "transparent"
                  Text {
                    anchors.centerIn: parent
                    text: cell.info.number
                    color: cell.info.today ? Theme.background : Theme.text
                    font.family: Theme.fontSans
                    font.pixelSize: widget.textMeta
                    font.weight: cell.info.today ? Font.DemiBold : Font.Normal
                  }
                }
                Repeater {
                  model: cell.info.items
                  delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: widget.s1 + 2
                    Dot {
                      tint: modelData.color
                      ring: modelData.task
                    }
                    Text {
                      Layout.fillWidth: true
                      text: (modelData.time ? modelData.time + "  " : "") + modelData.title
                      elide: Text.ElideRight
                      color: modelData.completed ? Theme.muted : Theme.text
                      font.strikeout: modelData.completed
                      font.family: Theme.fontSans
                      font.pixelSize: widget.textSmall
                    }
                  }
                }
                Text {
                  visible: cell.info.more > 0
                  text: "+" + cell.info.more + " more"
                  color: widget.shell.secondaryText
                  font.family: Theme.fontSans
                  font.pixelSize: widget.textSmall
                }
                Item { Layout.fillHeight: true }
              }
            }
          }
        }
      }
    }
  }
}
