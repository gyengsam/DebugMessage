unit CommonLogCore;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.SyncObjs, Vcl.Forms;

const
  PIPE_NAME = '\\.\pipe\DebugLogPipe';

type
  TLogData = packed record
    SetName: array[0..31] of Char;
    Lv1: Integer;
    Lv2: Integer; // used internally for stack depth
    Time: TDateTime;
    InspTime : Integer;
    DisplayOnly: Boolean;
    FuncName: array[0..127] of Char;
    Mode: array[0..19] of Char;
    Result: array[0..19] of Char;
    DataMsg: array[0..512] of Char;
  end;

  TDebugLogger = class
  private
    class var FCriticalSection: TCriticalSection;
    class constructor Create;
    class destructor Destroy;
  public
    class procedure Log(const SetName: string; const Lv1, InspTime: Integer; const FuncName, Mode, ResultMsg, DataMsg: string; const DisplayOnly: Boolean = False);
  end;

implementation

{ TDebugLogger }

class constructor TDebugLogger.Create;
begin
  FCriticalSection := TCriticalSection.Create;
end;

class destructor TDebugLogger.Destroy;
begin
  FCriticalSection.Free;
end;

function RtlCaptureStackBackTrace(FramesToSkip, FramesToCapture: ULONG; BackTrace: PPointer; BackTraceHash: PULONG): Word; stdcall; external 'kernel32.dll';

class procedure TDebugLogger.Log(const SetName: string; const Lv1, InspTime: Integer; const FuncName, Mode, ResultMsg, DataMsg: string; const DisplayOnly: Boolean = False);
var
  LogPacket: TLogData;
  LogFileName: string;
  F: TextFile;
  LogLine: string;
  PipeHandle: THandle;
  BytesWritten: DWORD;
  BackTrace: array[0..255] of Pointer;
  Depth: Integer;
begin
  // Depth calculation might be slightly off due to DLL indirection, but +1 frame skip compensates if called from wrapper.
  Depth := RtlCaptureStackBackTrace(1, 255, @BackTrace, nil);

  // 1. 데이터 패킷 구성
  ZeroMemory(@LogPacket, SizeOf(TLogData));
  StrPLCopy(LogPacket.SetName, SetName, High(LogPacket.SetName));
  LogPacket.Lv1 := Lv1;
  LogPacket.Lv2 := Depth;
  LogPacket.Time := Now;
  LogPacket.InspTime := InspTime;
  LogPacket.DisplayOnly := DisplayOnly;
  StrPLCopy(LogPacket.FuncName, FuncName, High(LogPacket.FuncName));
  StrPLCopy(LogPacket.Mode, Mode, High(LogPacket.Mode));
  StrPLCopy(LogPacket.Result, ResultMsg, High(LogPacket.Result));
  StrPLCopy(LogPacket.DataMsg, DataMsg, High(LogPacket.DataMsg));

  // 2. 파일 저장 로직
  if not DisplayOnly then
  begin
    LogLine := Format('[%s]'#9'%s'#9'%d'#9'%d'#9'%dmsec'#9'%s'#9'%s'#9'%s'#9'%s',
      [SetName, FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', LogPacket.Time),
       Lv1, Depth, InspTime, FuncName, Mode, ResultMsg, DataMsg]);

    FCriticalSection.Enter;
    try
      LogFileName := ExtractFilePath(Application.ExeName) + 
                     SetName + '_' + FormatDateTime('yyyymmdd', Now) + '.log';
      AssignFile(F, LogFileName);
      if FileExists(LogFileName) then
        Append(F)
      else
        Rewrite(F);
      try
        Writeln(F, LogLine);
      finally
        CloseFile(F);
      end;
    finally
      FCriticalSection.Leave;
    end;
  end;

  // 3. Named Pipe로 전송
  if WaitNamedPipe(PChar(PIPE_NAME), 100) then // 100ms 타임아웃
  begin
    PipeHandle := CreateFile(
      PChar(PIPE_NAME),
      GENERIC_WRITE,
      0,
      nil,
      OPEN_EXISTING,
      0,
      0);

    if PipeHandle <> INVALID_HANDLE_VALUE then
    begin
      try
        WriteFile(PipeHandle, LogPacket, SizeOf(TLogData), BytesWritten, nil);
      finally
        CloseHandle(PipeHandle);
      end;
    end;
  end;
end;

end.
