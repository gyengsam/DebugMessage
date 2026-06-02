unit CommonLog;

interface

uses
  Winapi.Windows, System.SysUtils;

type
  TDebugLogger = class
  public
    class procedure Log(const SetName: string; const Lv1, InspTime: Integer; const FuncName, Mode, ResultMsg, DataMsg: string; const DisplayOnly: Boolean = False);
  end;

// DLL Import
procedure WriteLogW(SetName: PWideChar; Lv1, InspTime: Integer; FuncName, Mode, ResultMsg, DataMsg: PWideChar; DisplayOnly: Boolean); stdcall; external 'CommonLogDLL.dll';
procedure WriteLogA(SetName: PAnsiChar; Lv1, InspTime: Integer; FuncName, Mode, ResultMsg, DataMsg: PAnsiChar; DisplayOnly: Boolean); stdcall; external 'CommonLogDLL.dll';

implementation

class procedure TDebugLogger.Log(const SetName: string; const Lv1, InspTime: Integer; const FuncName, Mode, ResultMsg, DataMsg: string; const DisplayOnly: Boolean = False);
begin
  WriteLogW(
    PWideChar(SetName),
    Lv1,
    InspTime,
    PWideChar(FuncName),
    PWideChar(Mode),
    PWideChar(ResultMsg),
    PWideChar(DataMsg),
    DisplayOnly
  );
end;

end.
