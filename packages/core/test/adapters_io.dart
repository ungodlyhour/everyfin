import 'dart:io';

import 'package:core/core.dart';
import 'package:core/io.dart';

const Background testBackground = IsolateBackground();
const Inflater testInflater = ZLibInflater();

List<int> deflate(List<int> bytes) => ZLibCodec(raw: true).encode(bytes);
