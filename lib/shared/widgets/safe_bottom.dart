import 'package:flutter/material.dart';

double safeBottom(BuildContext context, {double extra = 16}) =>
    MediaQuery.paddingOf(context).bottom + extra;