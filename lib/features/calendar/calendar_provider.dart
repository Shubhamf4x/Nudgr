import 'package:flutter/material.dart';

class CalendarProvider extends ChangeNotifier {
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  ({DateTime selectedDate, DateTime focusedDate}) get state =>
      (selectedDate: _date, focusedDate: _date);
  bool showAgenda = true;
  void selectDate(DateTime date) => focusOnDate(date, select: true);
  void focusOnDate(DateTime date, {bool select = false}) {
    if (date.year < 1900 || date.year > 2200) return;
    showAgenda = select;
    _date = DateUtils.dateOnly(date);
    notifyListeners();
  }
}
