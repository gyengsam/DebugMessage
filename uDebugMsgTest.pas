unit uDebugMsgTest;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, CommonLog, JclDebug;

type
  TForm1 = class(TForm)
    Button1: TButton;
    Button2: TButton;
    Button3: TButton;
    edSetNo: TEdit;
    Button4: TButton;
    Button5: TButton;
    Button6: TButton;
    procedure Button1Click(Sender: TObject);
    procedure Button2Click(Sender: TObject);
    procedure Button3Click(Sender: TObject);
    procedure Button4Click(Sender: TObject);
    procedure Button5Click(Sender: TObject);
    procedure Button6Click(Sender: TObject);
  private
    { Private declarations }
  public
    { Public declarations }
    procedure SubFunc_Level1;
    procedure SubFunc_Level2;
    procedure SubFunc_Level3;
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}

procedure TForm1.Button1Click(Sender: TObject);
begin
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', 'OK', '1st Function');
  SubFunc_Level1;
  SubFunc_Level2;
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', 'OK', '1st Function End');
end;

procedure TForm1.Button2Click(Sender: TObject);
begin
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', 'OK', 'Result=OK');
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', 'NG', 'Result=NG');
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', '--', 'Result=--');
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', 'Exception', 'Result=Exception');
end;

procedure TForm1.Button3Click(Sender: TObject);
var
  i : Integer;
  LogData : string;
begin
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', 'OK', 'Calc Start...');

  for i := 0 to 300 do
  begin
    LogData := format('Int Calc = %d', [i]);
    TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', 'OK', LogData, true);
    if i = 150 then
      TDebugLogger.Log(edSetNo.text, 1, -1, 'OrderFunction', 'Manual', 'OK', '---');

    Sleep(1);
  end;

  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', 'OK', 'Calc End');
end;

procedure TForm1.Button4Click(Sender: TObject);
begin
  WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', 'OK', '1st Function', false);
  SubFunc_Level1;
  SubFunc_Level2;
  WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', 'OK', '1st Function End', false);
end;

procedure TForm1.Button5Click(Sender: TObject);
begin
  WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', 'OK', 'Result=OK', false);
  WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', 'NG', 'Result=NG', false);
  WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', '--', 'Result=--', false);
  WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', 'Exception', 'Result=Exception', false);
end;

procedure TForm1.Button6Click(Sender: TObject);
var
  i : Integer;
  LogData : string;
begin
  WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', 'OK', 'Calc Start...', false);

  for i := 0 to 500 do
  begin
    LogData := format('Int Calc = %d', [i]);
    WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', 'OK', PWideChar(LogData), true);
    if i = 300 then
      WriteLogW(PWideChar(edSetNo.text), 1, -1, 'OrderFunction', 'Manual', 'OK', '---', false);

    Sleep(1);
  end;

  WriteLogW(PWideChar(edSetNo.text), 1, -1, PWideChar(ProcByLevel(0, true)), 'Manual', 'OK', 'Calc End', false);
end;

procedure TForm1.SubFunc_Level1;
begin
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', '--', 'SubFunc_Level1 Data');
end;

procedure TForm1.SubFunc_Level2;
begin
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', '--', 'SubFunc_Level2 Data');
  SubFunc_Level3;
end;

procedure TForm1.SubFunc_Level3;
begin
  TDebugLogger.Log(edSetNo.text, 1, -1, ProcByLevel(0, true), 'Manual', '--', 'SubFunc_Level3 Data');
end;

end.
