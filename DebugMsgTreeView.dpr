program DebugMsgTreeView;

uses
  Windows,
  SysUtils,
  Vcl.Forms,
  uDebugTreeView in 'uDebugTreeView.pas' {Form2},
  CommonLog in 'CommonLog.pas',
  CommonLogCore in 'CommonLogCore.pas';

var
  hMutex: THandle;

{$R *.res}

begin
  hMutex := CreateMutex(nil, True, 'Global\DebugMsgTreeView_Unique_Mutex_Name');

  if hMutex = 0 then
    Halt;

  if GetLastError = ERROR_ALREADY_EXISTS then
  begin
    MessageBox(0,
      '"DebugMsgTreeView.exe" is already running.',
      'Duplicate execution blocked',
      MB_ICONWARNING or MB_OK);
    CloseHandle(hMutex);
    Halt;
  end;

  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TfmDebugTreeView, fmDebugTreeView);
  System.ReportMemoryLeaksOnShutdown := True;
  Application.Run;

  CloseHandle(hMutex);
end.
