import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Windows only: ties emulators' lives to Console Cabinet's.
///
/// Every emulator we start goes into one Windows job object set to "kill on
/// close". The job's handle belongs to this process, so when the app goes
/// away for any reason (window closed, crash, Task Manager) Windows closes
/// the handle and ends every emulator in the job, and anything they started.
/// Closing the window normally still lets the play screen ask the emulator
/// to quit first, so it can save; this is the backstop.
class WinJob {
  WinJob._();

  static final _k = DynamicLibrary.open('kernel32.dll');

  static final _createJob = _k.lookupFunction<IntPtr Function(Pointer<Void>, Pointer<Utf16>),
      int Function(Pointer<Void>, Pointer<Utf16>)>('CreateJobObjectW');
  static final _setInfo = _k.lookupFunction<Int32 Function(IntPtr, Int32, Pointer<Void>, Uint32),
      int Function(int, int, Pointer<Void>, int)>('SetInformationJobObject');
  static final _openProcess =
      _k.lookupFunction<IntPtr Function(Uint32, Int32, Uint32), int Function(int, int, int)>('OpenProcess');
  static final _assign =
      _k.lookupFunction<Int32 Function(IntPtr, IntPtr), int Function(int, int)>('AssignProcessToJobObject');
  static final _closeHandle = _k.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');

  static const _extendedLimitInformation = 9;
  static const _killOnJobClose = 0x2000;
  static const _processSetQuota = 0x0100;
  static const _processTerminate = 0x0001;

  /// JOBOBJECT_EXTENDED_LIMIT_INFORMATION on 64-bit Windows; LimitFlags sits
  /// at byte 16 of its leading JOBOBJECT_BASIC_LIMIT_INFORMATION.
  static const _infoSize = 144;
  static const _limitFlagsOffset = 16;

  static int? _job;

  /// Kept open for the life of the app on purpose: closing it is what ends
  /// the emulators.
  static int? get _handle {
    final existing = _job;
    if (existing != null) return existing;
    final job = _createJob(nullptr, nullptr);
    if (job == 0) return null;
    final info = calloc<Uint8>(_infoSize);
    try {
      info.cast<Uint32>()[_limitFlagsOffset ~/ 4] = _killOnJobClose;
      if (_setInfo(job, _extendedLimitInformation, info.cast(), _infoSize) == 0) {
        _closeHandle(job);
        return null;
      }
    } finally {
      calloc.free(info);
    }
    return _job = job;
  }

  /// Puts process [pid] in the job. Returns false if Windows refused (the
  /// game still runs; it just won't be closed with the app).
  static bool adopt(int pid) {
    final job = _handle;
    if (job == null) return false;
    final proc = _openProcess(_processSetQuota | _processTerminate, 0, pid);
    if (proc == 0) return false;
    try {
      return _assign(job, proc) != 0;
    } finally {
      _closeHandle(proc);
    }
  }
}
