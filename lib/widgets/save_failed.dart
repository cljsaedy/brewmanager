import 'package:flutter/material.dart';

// the message when an autosave (count panel, tally, day note) didnt get into the db
// this almost never happens (like the tablet's storage being full), but the barista must know
// since they would think the change was saved
const String saveFailedText = 'Could not save that change. Try again.';

// shows the message at the bottom, a newer one replaces an older one instead of waiting in line
// messenger = taken before the screen changes, so it still works when the panel closes right after
void showSaveFailed(ScaffoldMessengerState messenger) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      const SnackBar(
        content: Text(saveFailedText),
        duration: Duration(seconds: 4),
      ),
    );
}
