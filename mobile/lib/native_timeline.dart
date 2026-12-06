import 'dart:ffi';
import 'dart:io';

typedef _RangeCheck = Int32 Function(Int64, Int64, Int64);
typedef _SplitCheck = Int32 Function(Int64, Int64, Int64, Int64);

class NativeTimeline {
  NativeTimeline._(this._validRange, this._canSplit);

  factory NativeTimeline.open() {
    try {
      final library = Platform.isAndroid
          ? DynamicLibrary.open('libqcut_core.so')
          : DynamicLibrary.process();
      final abi = library.lookupFunction<Int32 Function(), int Function()>(
        'qcut_abi_version',
      );
      if (abi() == 1) {
        return NativeTimeline._(
          library.lookupFunction<_RangeCheck, int Function(int, int, int)>(
            'qcut_valid_range',
          ),
          library.lookupFunction<_SplitCheck, int Function(int, int, int, int)>(
            'qcut_can_split',
          ),
        );
      }
    } on ArgumentError {
      // The Dart implementation also lets the screens run in widget tests.
    }
    return NativeTimeline._(null, null);
  }

  final int Function(int, int, int)? _validRange;
  final int Function(int, int, int, int)? _canSplit;

  bool get isNative => _validRange != null;

  bool validRange(int start, int end, int source) =>
      (_validRange?.call(start, end, source) ??
          (start >= 0 && start < end && end <= source ? 1 : 0)) ==
      1;

  bool canSplit(int start, int end, int point, {int minimum = 150}) =>
      (_canSplit?.call(start, end, point, minimum) ??
          (start >= 0 &&
                  minimum > 0 &&
                  point - start >= minimum &&
                  end - point >= minimum
              ? 1
              : 0)) ==
      1;
}
