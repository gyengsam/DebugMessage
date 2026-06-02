unit uDebugView;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ComCtrls, Vcl.StdCtrls, Vcl.Menus, Vcl.Clipbrd,
  CommonLogCore, CommonLog;

const
  WM_ADD_LOG = WM_USER + 100;

type
  PLogData = ^TLogData;

  // 파이프 수신 쓰레드
  TPipeServerThread = class(TThread)
  private
    FViewForm: TForm;
    FCreatedPipe: THandle;
    FReadBuffer: TLogData;
    procedure SyncUpdateUI;
  protected
    procedure Execute; override;
  public
    constructor Create(AForm: TForm);
  end;

  TfmDebugView = class(TForm)
    LabelStatus: TLabel;
    PageControl1: TPageControl;
    PopupMenu1: TPopupMenu;
    MenuClearLog: TMenuItem;
    MenuCopyText: TMenuItem;
    MenuCopyRow: TMenuItem; // 추가
    N1: TMenuItem;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure ListViewCustomDrawItem(Sender: TCustomListView; Item: TListItem;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure ListViewCustomDrawSubItem(Sender: TCustomListView; Item: TListItem;
      SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure MenuClearLogClick(Sender: TObject);
    procedure MenuCopyTextClick(Sender: TObject);
    procedure MenuCopyRowClick(Sender: TObject); // 추가
    procedure ListViewMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
  private
    FPipeThread: TPipeServerThread;
    FLastClickedText: string;
    function GetOrCreateTab(const SetName: string): TListView;
    procedure WMAddLog(var Msg: TMessage); message WM_ADD_LOG;
  public
    procedure AddLogItem(const Rec: TLogData);
  end;

var
  fmDebugView: TfmDebugView;

implementation

{$R *.dfm}

{ TPipeServerThread }

constructor TPipeServerThread.Create(AForm: TForm);
begin
  inherited Create(False);
  FViewForm := AForm;
  FreeOnTerminate := False;
end;

procedure TPipeServerThread.Execute;
var
  BytesRead: DWORD;
  Connected: Boolean;
  NewData: PLogData;
begin
  while not Terminated do
  begin
    FCreatedPipe := CreateNamedPipe(
      PChar(PIPE_NAME),
      PIPE_ACCESS_INBOUND,
      PIPE_TYPE_MESSAGE or PIPE_READMODE_MESSAGE or PIPE_WAIT,
      PIPE_UNLIMITED_INSTANCES,
      SizeOf(TLogData),
      SizeOf(TLogData),
      0,
      nil);

    if FCreatedPipe = INVALID_HANDLE_VALUE then
    begin
      Sleep(100);
      Continue;
    end;

    Connected := ConnectNamedPipe(FCreatedPipe, nil) or (GetLastError = ERROR_PIPE_CONNECTED);

    if Terminated then 
    begin
      CloseHandle(FCreatedPipe);
      Break;
    end;

    if Connected then
    begin
      if ReadFile(FCreatedPipe, FReadBuffer, SizeOf(TLogData), BytesRead, nil) then
      begin
        if BytesRead = SizeOf(TLogData) then
        begin
          New(NewData);
          NewData^ := FReadBuffer;
          PostMessage(FViewForm.Handle, WM_ADD_LOG, WPARAM(NewData), 0);
        end;
      end;
    end;

    DisconnectNamedPipe(FCreatedPipe);
    CloseHandle(FCreatedPipe);
  end;
end;

procedure TPipeServerThread.SyncUpdateUI;
begin
  if FViewForm is TfmDebugView then
    TfmDebugView(FViewForm).AddLogItem(FReadBuffer);
end;

{ TViewForm }

procedure TfmDebugView.WMAddLog(var Msg: TMessage);
var
  PData: PLogData;
begin
  PData := PLogData(Msg.WParam);
  if PData <> nil then
  begin
    try
      AddLogItem(PData^);
    finally
      Dispose(PData);
    end;
  end;
end;

procedure TfmDebugView.FormCreate(Sender: TObject);
begin
  Caption := 'Debug History (Pipe Server)';
  PageControl1.Align := alClient;

  // 시작 시 창을 화면 좌측 하단에 위치하도록 설정
  fmDebugView.Position := poDesigned;
  fmDebugView.Left := Screen.WorkAreaRect.Left;
  fmDebugView.Top := Screen.WorkAreaRect.Bottom - Height;

  FPipeThread := TPipeServerThread.Create(Self);
  LabelStatus.Caption := 'Pipe Server Running: ' + PIPE_NAME;
end;

procedure TfmDebugView.FormDestroy(Sender: TObject);
var
  DummyPipe: THandle;
begin
  if FPipeThread <> nil then
  begin
    FPipeThread.Terminate;
    DummyPipe := CreateFile(PChar(PIPE_NAME), GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
    if DummyPipe <> INVALID_HANDLE_VALUE then
      CloseHandle(DummyPipe);
    FPipeThread.WaitFor;
    FPipeThread.Free;
  end;
end;

function TfmDebugView.GetOrCreateTab(const SetName: string): TListView;
var
  i: Integer;
  Tab: TTabSheet;
  LV: TListView;
begin
  for i := 0 to PageControl1.PageCount - 1 do
  begin
    if PageControl1.Pages[i].Caption = SetName then
    begin
      Result := PageControl1.Pages[i].Controls[0] as TListView;
      Exit;
    end;
  end;

  Tab := TTabSheet.Create(PageControl1);
  Tab.PageControl := PageControl1;
  Tab.Caption := SetName;
  
  LV := TListView.Create(Tab);
  LV.Parent := Tab;
  LV.Align := alClient;
  LV.ViewStyle := vsReport;
  LV.GridLines := True;
  LV.RowSelect := True;
  LV.ReadOnly := True;
  LV.DoubleBuffered := True;
  
  LV.OnCustomDrawItem := ListViewCustomDrawItem;
  LV.OnCustomDrawSubItem := ListViewCustomDrawSubItem;
  LV.OnMouseDown := ListViewMouseDown;
  LV.PopupMenu := PopupMenu1;

  //with LV.Columns.Add do begin Caption := 'Lv1'; Width := 50; end;
  //with LV.Columns.Add do begin Caption := 'Lv2'; Width := 50; end;
  with LV.Columns.Add do begin Caption := 'Time'; Width := 80; end;
  with LV.Columns.Add do begin Caption := 'InspTime'; Width := 80; end;
  with LV.Columns.Add do begin Caption := 'FuncName'; Width := 150; end;
  with LV.Columns.Add do begin Caption := 'Mode'; Width := 80; end;
  with LV.Columns.Add do begin Caption := 'Ok/Ng'; Width := 60; end;
  with LV.Columns.Add do begin Caption := 'Data'; Width := 400; end;

  Result := LV;
end;

procedure TfmDebugView.AddLogItem(const Rec: TLogData);
var
  Item: TListItem;
  TargetListView: TListView;
  SetNameStr: string;
  IsNew: Boolean;
begin
  SetNameStr := Rec.SetName;
  TargetListView := GetOrCreateTab(SetNameStr);

  Item := nil;
  IsNew := False;

  if Rec.DisplayOnly and (TargetListView.Items.Count > 0) then
  begin
    // 맨 마지막 항목과 FuncName이 같은 경우에만 업데이트
    if (TargetListView.Items[TargetListView.Items.Count - 1].SubItems.Count > 1) and
       (TargetListView.Items[TargetListView.Items.Count - 1].SubItems[1] = string(Rec.FuncName)) then
    begin
      Item := TargetListView.Items[TargetListView.Items.Count - 1];
    end;
  end;

  TargetListView.Items.BeginUpdate;
  try
    if Item = nil then
    begin
      Item := TargetListView.Items.Add;
      IsNew := True;
    end;

    Item.Caption := FormatDateTime('hh:nn:ss.zzz', Rec.Time);
    
    if not IsNew then
      Item.SubItems.Clear;

    if Rec.InspTime = -1 then
      Item.SubItems.Add('--')
    else
      Item.SubItems.Add(format('%dmsec', [Rec.InspTime]));

    Item.SubItems.Add(Rec.FuncName);
    Item.SubItems.Add(Rec.Mode);
    Item.SubItems.Add(Rec.Result);
    Item.SubItems.Add(Rec.DataMsg);
    
    if not Rec.DisplayOnly then
      Item.MakeVisible(False)
    else
      TargetListView.Invalidate;
  finally
    TargetListView.Items.EndUpdate;
  end;
end;

procedure TfmDebugView.ListViewCustomDrawItem(Sender: TCustomListView; Item: TListItem;
  State: TCustomDrawState; var DefaultDraw: Boolean);
begin
  if (Item.Index mod 2) = 0 then
    Sender.Canvas.Brush.Color := clWhite
  else
    Sender.Canvas.Brush.Color := $00E1FFFF;

  Sender.Canvas.Brush.Style := bsSolid;
  Sender.Canvas.Font.Color := clBlack;
  
  DefaultDraw := True;
end;

procedure TfmDebugView.ListViewCustomDrawSubItem(Sender: TCustomListView; Item: TListItem;
  SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
begin
  if (Item.Index mod 2) = 0 then
    Sender.Canvas.Brush.Color := clWhite
  else
    Sender.Canvas.Brush.Color := $00E1FFFF;

  Sender.Canvas.Brush.Style := bsSolid;

  Sender.Canvas.Font.Color := clBlack;
  if (Item.SubItems.Count >= 4) then
  begin
    if (Item.SubItems[3] = 'NG') then
      Sender.Canvas.Font.Color := clRed
    else if (Item.SubItems[3] = 'OK') then
      Sender.Canvas.Font.Color := clBlue;
  end;

  DefaultDraw := True;
end;

procedure TfmDebugView.ListViewMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  LV: TListView;
  Item: TListItem;
  i, CurrentLeft: Integer;
begin
  if Sender is TListView then
  begin
    LV := TListView(Sender);
    Item := LV.GetItemAt(X, Y);
    
    if Item <> nil then
    begin
      CurrentLeft := 0;
      CurrentLeft := CurrentLeft + LV.Columns[0].Width;
      
      if X < CurrentLeft then
      begin
        FLastClickedText := Item.Caption;
      end
      else
      begin
        for i := 0 to Item.SubItems.Count - 1 do
        begin
          if (i + 1) < LV.Columns.Count then
          begin
            CurrentLeft := CurrentLeft + LV.Columns[i+1].Width;
            if X < CurrentLeft then
            begin
              FLastClickedText := Item.SubItems[i];
              Break;
            end;
          end;
        end;
      end;
    end
    else
      FLastClickedText := '';
  end;
end;

procedure TfmDebugView.MenuCopyTextClick(Sender: TObject);
begin
  if FLastClickedText <> '' then
  begin
    Clipboard.AsText := FLastClickedText;
  end;
end;

// 전체 행 복사 (Tab 구분)
procedure TfmDebugView.MenuCopyRowClick(Sender: TObject);
var
  ActiveTab: TTabSheet;
  LV: TListView;
  Item: TListItem;
  RowText: string;
  i: Integer;
begin
  ActiveTab := PageControl1.ActivePage;
  if (ActiveTab <> nil) and (ActiveTab.ControlCount > 0) then
  begin
    if ActiveTab.Controls[0] is TListView then
    begin
      LV := TListView(ActiveTab.Controls[0]);
      
      if LV.Selected <> nil then
      begin
        Item := LV.Selected;
        RowText := Item.Caption;
        for i := 0 to Item.SubItems.Count - 1 do
          RowText := RowText + #9 + Item.SubItems[i];
        
        Clipboard.AsText := RowText;
      end;
    end;
  end;
end;

procedure TfmDebugView.MenuClearLogClick(Sender: TObject);
var
  ActiveTab: TTabSheet;
begin
  ActiveTab := PageControl1.ActivePage;
  if (ActiveTab <> nil) and (ActiveTab.ControlCount > 0) then
  begin
    if ActiveTab.Controls[0] is TListView then
      TListView(ActiveTab.Controls[0]).Items.Clear;
  end;
end;

end.
