// Hotell Nyheim – skrivebeskyttet JSON-endepunkt for TV-skjermen (engangsoppsett i script.google.com).
// Leverer innholdet i nils-styring.json (Google Disk) med CORS-vennlig JSON, eller JSONP når ?callback=… er satt.
var FILE_ID = '1KcaZvV7qbcAEHczhgwbMvIb1YkhL_AQj'; // nils-styring.json

function doGet(e) {
  var t = DriveApp.getFileById(FILE_ID).getBlob().getDataAsString('UTF-8');
  var cb = e && e.parameter && e.parameter.callback;
  if (cb && /^[A-Za-z_$][\w$.]*$/.test(cb)) {
    return ContentService.createTextOutput(cb + '(' + t + ')').setMimeType(ContentService.MimeType.JAVASCRIPT);
  }
  return ContentService.createTextOutput(t).setMimeType(ContentService.MimeType.JSON);
}
