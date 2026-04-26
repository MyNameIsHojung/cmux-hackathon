#!/usr/bin/osascript -l JavaScript
ObjC.import('Foundation');

function pad(n) { return n < 10 ? '0' + n : '' + n; }

function toISO(d) {
  var off = -d.getTimezoneOffset();
  var sign = off >= 0 ? '+' : '-';
  var ho = Math.floor(Math.abs(off) / 60);
  var mo = Math.abs(off) % 60;
  return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate())
    + 'T' + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds())
    + sign + pad(ho) + ':' + pad(mo);
}

function run() {
  var Calendar = Application('Calendar');
  var calendars = Calendar.calendars();

  var now = new Date();
  var startOfDay = new Date(now);
  startOfDay.setHours(0, 0, 0, 0);
  var endOfDay = new Date(startOfDay);
  endOfDay.setDate(endOfDay.getDate() + 1);
  var lookback = new Date(now.getTime() - 2 * 60 * 60 * 1000);

  var results = [];
  for (var i = 0; i < calendars.length; i++) {
    var cal = calendars[i];
    try {
      var events = cal.events.whose({
        _and: [
          { startDate: { _greaterThanEquals: lookback } },
          { startDate: { _lessThan: endOfDay } }
        ]
      })();
      for (var j = 0; j < events.length; j++) {
        var e = events[j];
        try {
          results.push({
            id: e.uid(),
            title: e.summary() || '',
            start: toISO(e.startDate()),
            end: toISO(e.endDate()),
            location: e.location() || null,
            notes: e.description() || null
          });
        } catch (ev) { /* skip malformed */ }
      }
    } catch (ce) { /* skip inaccessible calendar */ }
  }
  return JSON.stringify(results);
}
