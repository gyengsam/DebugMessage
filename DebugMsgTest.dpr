program DebugMsgTest;

uses
  Vcl.Forms,
  uDebugMsgTest in 'uDebugMsgTest.pas' {Form1},
  CommonLog in 'CommonLog.pas',
  CommonLogCore in 'CommonLogCore.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TForm1, Form1);
  System.ReportMemoryLeaksOnShutdown := True;
  Application.Run;
end.
