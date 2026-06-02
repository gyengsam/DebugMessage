program DebugMsgView;

uses
  Vcl.Forms,
  uDebugView in 'uDebugView.pas' {fmDebugView},
  CommonLog in 'CommonLog.pas',
  CommonLogCore in 'CommonLogCore.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TfmDebugView, fmDebugView);
  System.ReportMemoryLeaksOnShutdown := True;
  Application.Run;
end.
