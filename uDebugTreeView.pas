unit uDebugTreeView;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.ComCtrls, Vcl.StdCtrls, Vcl.Menus, Vcl.Clipbrd, CommonLog,
  CommonLogCore, VirtualTrees, VirtualTrees.Types, System.Generics.Collections, System.Win.Registry;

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

  PLogNodeData = ^TLogNodeData;
  TLogNodeData = record
    IsGroup: Boolean;
    Text: string;
    DataMsg: string;
    SetName: string;
    Lv2: Integer;
    Time: TDateTime;
    InspTime: Integer;
    Mode: string;
    ResultStr: string;
  end;

  TDepthNodes = array[0..8192] of PVirtualNode;
  PDepthNodes = ^TDepthNodes;

  TTreeDepthTracker = class
  public
    Path: TList<Integer>;
    MaxChildDepths: TDictionary<Integer, Integer>;
    constructor Create;
    destructor Destroy; override;
    procedure Reset(const ABaseDepth: Integer);
    function AdjustDepth(const ALv1, ALv2: Integer): Integer;
  end;

  TfmDebugTreeView = class(TForm)
    LabelStatus: TLabel;
    PageControl1: TPageControl;
    PopupMenu1: TPopupMenu;
    MenuClearLog: TMenuItem;
    MenuCopyText: TMenuItem;
    MenuCopyRow: TMenuItem;
    MenuLoadLog: TMenuItem;
    N1: TMenuItem;
    OpenDialog1: TOpenDialog;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure MenuClearLogClick(Sender: TObject);
    procedure MenuCopyTextClick(Sender: TObject);
    procedure MenuCopyRowClick(Sender: TObject);
    procedure MenuLoadLogClick(Sender: TObject);
    procedure MenuAutoCollapseClick(Sender: TObject);
    //procedure PageControl1Change(Sender: TObject);
  private
    FMenuAutoCollapse: TMenuItem;
    FPipeThread: TPipeServerThread;
    FTabDict: TDictionary<string, TVirtualStringTree>;
    FDepthDict: TDictionary<TVirtualStringTree, PDepthNodes>;
    FLastFuncDict: TDictionary<TVirtualStringTree, string>;
    FTrackerDict: TDictionary<TVirtualStringTree, TTreeDepthTracker>;
    FLastClickedText: string;

    procedure WMAddLog(var Msg: TMessage); message WM_ADD_LOG;
    function GetOrCreateTab(const SetName: string): TVirtualStringTree;
    procedure TreeGetText(Sender: TBaseVirtualTree; Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType; var CellText: string);
    procedure TreeFreeNode(Sender: TBaseVirtualTree; Node: PVirtualNode);
    procedure TreePaintText(Sender: TBaseVirtualTree; const TargetCanvas: TCanvas; Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType);
    procedure TreeBeforeCellPaint(Sender: TBaseVirtualTree; TargetCanvas: TCanvas; Node: PVirtualNode; Column: TColumnIndex; CellPaintMode: TVTCellPaintMode; CellRect: TRect; var ContentRect: TRect);
    procedure TreeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);

    procedure LoadLogFromFile(const FileName: string);
    procedure CollapseOtherBranches(Tree: TVirtualStringTree; Node: PVirtualNode);
    procedure LoadConfig;
    procedure SaveConfig;
  public
    procedure AddLogItem(const Rec: TLogData);
  end;

var
  fmDebugTreeView: TfmDebugTreeView;

implementation

{$R *.dfm}

{ TTreeDepthTracker }

constructor TTreeDepthTracker.Create;
begin
  inherited Create;
  Path := TList<Integer>.Create;
  MaxChildDepths := TDictionary<Integer, Integer>.Create;
end;

destructor TTreeDepthTracker.Destroy;
begin
  Path.Free;
  MaxChildDepths.Free;
  inherited Destroy;
end;

procedure TTreeDepthTracker.Reset(const ABaseDepth: Integer);
begin
  Path.Clear;
  if ABaseDepth >= 0 then
    Path.Add(ABaseDepth);
  MaxChildDepths.Clear;
end;

function TTreeDepthTracker.AdjustDepth(const ALv1, ALv2: Integer): Integer;
var
  IndexOfDepth, TopDepth, MaxChild: Integer;
begin
  if (ALv1 = 0) or (Path.Count = 0) then
  begin
    Reset(ALv2);
    Result := ALv2;
    Exit;
  end;

  IndexOfDepth := Path.IndexOf(ALv2);
  if IndexOfDepth <> -1 then
  begin
    while Path.Count > IndexOfDepth + 1 do
      Path.Delete(Path.Count - 1);
    Result := ALv2;
    Exit;
  end;

  while (Path.Count > 1) and (Path[Path.Count - 1] > ALv2) do
    Path.Delete(Path.Count - 1);

  TopDepth := Path[Path.Count - 1];
  if ALv2 > TopDepth then
  begin
    if MaxChildDepths.TryGetValue(TopDepth, MaxChild) then
    begin
      if ALv2 < MaxChild then
      begin
        Result := TopDepth;
        Exit;
      end;
    end;

    MaxChildDepths.AddOrSetValue(TopDepth, ALv2);
    Path.Add(ALv2);
    Result := ALv2;
  end
  else
  begin
    Result := TopDepth;
  end;
end;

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
  if FViewForm is TfmDebugTreeView then
    TfmDebugTreeView(FViewForm).AddLogItem(FReadBuffer);
end;

{ TViewForm }

procedure TfmDebugTreeView.FormCreate(Sender: TObject);
var
  Sep: TMenuItem;
begin
  Caption := 'Debug History (Virtual-TreeView)';
  PageControl1.Align := alClient;
  
  FTabDict := TDictionary<string, TVirtualStringTree>.Create;
  FDepthDict := TDictionary<TVirtualStringTree, PDepthNodes>.Create;
  FLastFuncDict := TDictionary<TVirtualStringTree, string>.Create;
  FTrackerDict := TDictionary<TVirtualStringTree, TTreeDepthTracker>.Create;

  Sep := TMenuItem.Create(Self);
  Sep.Caption := '-';
  PopupMenu1.Items.Add(Sep);

  FMenuAutoCollapse := TMenuItem.Create(Self);
  FMenuAutoCollapse.Caption := '자동 축소 (마지막 로그만 확장)';
  FMenuAutoCollapse.OnClick := MenuAutoCollapseClick;
  PopupMenu1.Items.Add(FMenuAutoCollapse);

  LoadConfig;

  fmDebugTreeView.Position := poDesigned;
  fmDebugTreeView.Left := Screen.WorkAreaRect.Left;
  fmDebugTreeView.Top := Screen.WorkAreaRect.Bottom - Height;

  FPipeThread := TPipeServerThread.Create(Self);
  LabelStatus.Caption := 'Pipe Server Running: ' + PIPE_NAME;
end;

procedure TfmDebugTreeView.FormDestroy(Sender: TObject);
var
  Depths: PDepthNodes;
  Tracker: TTreeDepthTracker;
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
    
  for Depths in FDepthDict.Values do
    FreeMem(Depths);

  for Tracker in FTrackerDict.Values do
    Tracker.Free;
    
  FTabDict.Free;
  FDepthDict.Free;
  FLastFuncDict.Free;
  FTrackerDict.Free;
end;

function TfmDebugTreeView.GetOrCreateTab(const SetName: string): TVirtualStringTree;
  var
    Tab: TTabSheet;
    Tree: TVirtualStringTree;
    TreeCol: TVirtualTreeColumn;
    NewDepths: PDepthNodes;
  begin
    if FTabDict.TryGetValue(SetName, Tree) then
    begin
      Result := Tree;
      Exit;
    end;

  Tab := TTabSheet.Create(PageControl1);
  Tab.PageControl := PageControl1;
  Tab.Caption := SetName;
  
  Tree := TVirtualStringTree.Create(Tab);
  Tree.Parent := Tab;
  Tree.Align := alClient;
  
  Tree.NodeDataSize := SizeOf(TLogNodeData);
  Tree.OnGetText := TreeGetText;
  Tree.OnFreeNode := TreeFreeNode;
  Tree.OnPaintText := TreePaintText;
  Tree.OnBeforeCellPaint := TreeBeforeCellPaint;
  Tree.OnMouseDown := TreeMouseDown;
  Tree.PopupMenu := PopupMenu1;

  Tree.Header.Options := Tree.Header.Options + [hoVisible, hoDrag];
  Tree.TreeOptions.SelectionOptions := Tree.TreeOptions.SelectionOptions + [toFullRowSelect];
  Tree.TreeOptions.PaintOptions := Tree.TreeOptions.PaintOptions + [toShowRoot, toShowTreeLines, toThemeAware];
  Tree.TreeOptions.AutoOptions := Tree.TreeOptions.AutoOptions + [toAutoDropExpand, toAutoScrollOnExpand];

  Tree.Header.Columns.Add.Text := 'Function Name';
  Tree.Header.Columns[0].Width := 200;

  Tree.Header.Columns.Add.Text := 'Time';
  Tree.Header.Columns[1].Width := 80;

  Tree.Header.Columns.Add.Text := 'InspTime';
  Tree.Header.Columns[2].Width := 50;

  Tree.Header.Columns.Add.Text := 'Mode';
  Tree.Header.Columns[3].Width := 50;

  Tree.Header.Columns.Add.Text := 'Ok/Ng';
  Tree.Header.Columns[4].Width := 50;

  Tree.Header.Columns.Add.Text := 'Data';
  Tree.Header.Columns[5].Width := 300;

  FTabDict.Add(SetName, Tree);
  GetMem(NewDepths, SizeOf(TDepthNodes));
  ZeroMemory(NewDepths, SizeOf(TDepthNodes));
  FDepthDict.Add(Tree, NewDepths);
  FLastFuncDict.Add(Tree, '');
  FTrackerDict.Add(Tree, TTreeDepthTracker.Create);
  Result := Tree;
end;

procedure TfmDebugTreeView.AddLogItem(const Rec: TLogData);
var
  Tree: TVirtualStringTree;
  SetNameStr: string;
  NodeData: PLogNodeData;
  Depths: PDepthNodes;
  I, Depth: Integer;
  ParentNode, GroupNode, NewNode, P: PVirtualNode;
  FullFuncName: string;
  LastFunc: string;
  Tracker: TTreeDepthTracker;
begin
  SetNameStr := string(Rec.SetName);
  Tree := GetOrCreateTab(SetNameStr);

  FullFuncName := string(Rec.FuncName);
  if Trim(FullFuncName) = '' then
    FullFuncName := 'Unknown Function';

  Depths := FDepthDict[Tree];
  FLastFuncDict.TryGetValue(Tree, LastFunc);

  if FTrackerDict.TryGetValue(Tree, Tracker) then
    Depth := Tracker.AdjustDepth(Rec.Lv1, Rec.Lv2)
  else
    Depth := Rec.Lv2;

  if Depth < 0 then Depth := 0;
  if Depth > 8191 then Depth := 8191;

  ParentNode := nil;
  // Find nearest valid parent looking up
  for I := Depth - 1 downto 0 do
  begin
    if Depths^[I] <> nil then
    begin
      ParentNode := Depths^[I];
      Break;
    end;
  end;

  if Rec.DisplayOnly and (Depths^[Depth] <> nil) and (LastFunc = FullFuncName) then
  begin
    // Update existing node without creating a new one
    NewNode := Depths^[Depth];
    NodeData := Tree.GetNodeData(NewNode);
    NodeData^.DataMsg := string(Rec.DataMsg);
    NodeData^.Time := Rec.Time;
    NodeData^.InspTime := Rec.InspTime;
    NodeData^.Mode := string(Rec.Mode);
    NodeData^.ResultStr := string(Rec.Result);
    
    Tree.InvalidateNode(NewNode);
    Tree.ScrollIntoView(NewNode, False);
    Exit;
  end;

  // Append leaf message as the main node itself
  NewNode := Tree.AddChild(ParentNode);
  NodeData := Tree.GetNodeData(NewNode);
  NodeData^.IsGroup := False;
  NodeData^.Text := FullFuncName;
  NodeData^.DataMsg := string(Rec.DataMsg);
  NodeData^.SetName := string(Rec.SetName);
  //NodeData^.Lv1 := Rec.Lv1;
  NodeData^.Lv2 := Rec.Lv2;
  NodeData^.Time := Rec.Time;
  NodeData^.InspTime := Rec.InspTime;
  NodeData^.Mode := string(Rec.Mode);
  NodeData^.ResultStr := string(Rec.Result);

  // Update depths state
  Depths^[Depth] := NewNode;
  FLastFuncDict.AddOrSetValue(Tree, FullFuncName);
  
  // Invalidate deeper nodes 
  for I := Depth + 1 to 8191 do
    Depths^[I] := nil;
    
  if ParentNode <> nil then
  begin
    P := ParentNode;
    while P <> nil do
    begin
      Tree.Expanded[P] := True;
      P := P.Parent;
      if P = Tree.RootNode then Break;
    end;
  end;

  if FMenuAutoCollapse.Checked then
  begin
    if ParentNode <> nil then
      CollapseOtherBranches(Tree, ParentNode)
    else
      CollapseOtherBranches(Tree, NewNode);
  end;

  Tree.ScrollIntoView(NewNode, False);
end;

procedure TfmDebugTreeView.TreeGetText(Sender: TBaseVirtualTree; Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType; var CellText: string);
var
  Data: PLogNodeData;
begin
  Data := Sender.GetNodeData(Node);
  if Data = nil then Exit;

  CellText := '';
  
  case Column of
    0: CellText := Data^.Text;
    1: CellText := FormatDateTime('hh:nn:ss.zzz', Data^.Time);
    2: if Data^.InspTime = -1 then CellText := '--' else CellText := Format('%dmsec', [Data^.InspTime]);
    3: CellText := Data^.Mode;
    4: CellText := Data^.ResultStr;
    5: CellText := Data^.DataMsg;
  end;
end;

procedure TfmDebugTreeView.TreeFreeNode(Sender: TBaseVirtualTree; Node: PVirtualNode);
var
  Data: PLogNodeData;
begin
  Data := Sender.GetNodeData(Node);
  if Data <> nil then
  begin
    Data^.Text := '';
    Data^.DataMsg := '';
    Data^.Mode := '';
    Data^.ResultStr := '';
    Data^.SetName := '';
  end;
end;

procedure TfmDebugTreeView.TreePaintText(Sender: TBaseVirtualTree; const TargetCanvas: TCanvas; Node: PVirtualNode; Column: TColumnIndex; TextType: TVSTTextType);
var
  Data: PLogNodeData;
begin
  Data := Sender.GetNodeData(Node);
  if Data = nil then Exit;

  if Data^.ResultStr = 'OK' then
    TargetCanvas.Font.Color := clBlue
  else if Data^.ResultStr = 'NG' then
    TargetCanvas.Font.Color := clRed
  else if Data^.ResultStr = 'Exception' then
    TargetCanvas.Font.Color := clPurple;
end;

procedure TfmDebugTreeView.TreeBeforeCellPaint(Sender: TBaseVirtualTree; TargetCanvas: TCanvas; Node: PVirtualNode; Column: TColumnIndex; CellPaintMode: TVTCellPaintMode; CellRect: TRect; var ContentRect: TRect);
begin
  if Odd(Sender.AbsoluteIndex(Node)) then
  begin
    TargetCanvas.Brush.Color := $00EFFFFF; // Light yellow
    TargetCanvas.FillRect(CellRect);
  end;
end;

procedure TfmDebugTreeView.WMAddLog(var Msg: TMessage);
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

procedure TfmDebugTreeView.TreeMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Tree: TVirtualStringTree;
  HitInfo: THitInfo;
  Data: PLogNodeData;
begin
  if Sender is TVirtualStringTree then
  begin
    Tree := TVirtualStringTree(Sender);
    Tree.GetHitTestInfoAt(X, Y, True, HitInfo);
    
    if HitInfo.HitNode <> nil then
    begin
      Data := Tree.GetNodeData(HitInfo.HitNode);
      if Data <> nil then
      begin
        case HitInfo.HitColumn of
          0: FLastClickedText := Data^.Text;
          3: FLastClickedText := Data^.Mode;
          4: FLastClickedText := Data^.ResultStr;
          5: FLastClickedText := Data^.DataMsg;
        else
          FLastClickedText := Data^.DataMsg;
        end;
      end;
    end;
  end;
end;

procedure TfmDebugTreeView.MenuCopyTextClick(Sender: TObject);
begin
  if FLastClickedText <> '' then
    Clipboard.AsText := FLastClickedText;
end;

procedure TfmDebugTreeView.MenuCopyRowClick(Sender: TObject);
var
  ActiveTab: TTabSheet;
  Tree: TVirtualStringTree;
  Node: PVirtualNode;
  Data: PLogNodeData;
begin
  ActiveTab := PageControl1.ActivePage;
  if (ActiveTab <> nil) and (ActiveTab.ControlCount > 0) then
  begin
    if ActiveTab.Controls[0] is TVirtualStringTree then
    begin
      Tree := TVirtualStringTree(ActiveTab.Controls[0]);
      Node := Tree.GetFirstSelected;
      if Node <> nil then
      begin
        Data := Tree.GetNodeData(Node);
        if Data <> nil then
        begin
          Clipboard.AsText := Format('%s'#9'%s'#9'%dmsec'#9'%s'#9'%s'#9'%s',
            [Data^.Text, FormatDateTime('hh:nn:ss.zzz', Data^.Time), Data^.InspTime, Data^.Mode, Data^.ResultStr, Data^.DataMsg]);
        end;
      end;
    end;
  end;
end;

procedure TfmDebugTreeView.MenuClearLogClick(Sender: TObject);
var
  ActiveTab: TTabSheet;
  Tree: TVirtualStringTree;
  Depths: PDepthNodes;
  Tracker: TTreeDepthTracker;
begin
  ActiveTab := PageControl1.ActivePage;
  if (ActiveTab <> nil) and (ActiveTab.ControlCount > 0) then
  begin
    if ActiveTab.Controls[0] is TVirtualStringTree then
    begin
      Tree := TVirtualStringTree(ActiveTab.Controls[0]);
      Tree.Clear;
      if FDepthDict.TryGetValue(Tree, Depths) then
        ZeroMemory(Depths, SizeOf(TDepthNodes));
      FLastFuncDict.AddOrSetValue(Tree, '');
      if FTrackerDict.TryGetValue(Tree, Tracker) then
        Tracker.Reset(-1);
    end;
  end;
end;

procedure TfmDebugTreeView.MenuLoadLogClick(Sender: TObject);
begin
  if OpenDialog1.Execute then
  begin
    LoadLogFromFile(OpenDialog1.FileName);
  end;
end;

procedure TfmDebugTreeView.MenuAutoCollapseClick(Sender: TObject);
begin
  FMenuAutoCollapse.Checked := not FMenuAutoCollapse.Checked;
  SaveConfig;
end;

procedure TfmDebugTreeView.CollapseOtherBranches(Tree: TVirtualStringTree; Node: PVirtualNode);
var
  LParentNode, Sibling: PVirtualNode;
begin
  if Node = nil then Exit;
  LParentNode := Node.Parent;
  if LParentNode = Tree.RootNode then
    LParentNode := nil;

  if LParentNode <> nil then
    Sibling := LParentNode.FirstChild
  else
    Sibling := Tree.GetFirst;

  while Sibling <> nil do
  begin
    if Sibling <> Node then
      Tree.Expanded[Sibling] := False;
    Sibling := Sibling.NextSibling;
  end;

  if LParentNode <> nil then
    CollapseOtherBranches(Tree, LParentNode);
end;

procedure TfmDebugTreeView.LoadConfig;
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey('Software\DebugMsgTreeView', False) then
    begin
      if Reg.ValueExists('AutoCollapse') then
        FMenuAutoCollapse.Checked := Reg.ReadBool('AutoCollapse')
      else
        FMenuAutoCollapse.Checked := True;
      Reg.CloseKey;
    end
    else
      FMenuAutoCollapse.Checked := True;
  finally
    Reg.Free;
  end;
end;

procedure TfmDebugTreeView.SaveConfig;
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create(KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey('Software\DebugMsgTreeView', True) then
    begin
      Reg.WriteBool('AutoCollapse', FMenuAutoCollapse.Checked);
      Reg.CloseKey;
    end;
  finally
    Reg.Free;
  end;
end;


procedure TfmDebugTreeView.LoadLogFromFile(const FileName: string);
var
  LogLines: TStringList;
  I: Integer;
  Line: string;
  Fields: TStringList;
  Rec: TLogData;
  SetStr: string;
begin
  LogLines := TStringList.Create;
  Fields := TStringList.Create;
  try
    LogLines.LoadFromFile(FileName);
    Fields.Delimiter := #9;
    Fields.StrictDelimiter := True;

    for I := 0 to LogLines.Count - 1 do
    begin
      Line := LogLines[I];
      if Trim(Line) = '' then Continue;
      
      Fields.DelimitedText := Line;
      if Fields.Count >= 8 then
      begin
        ZeroMemory(@Rec, SizeOf(TLogData));
        
        // New format: [%d]    %s    %d    %dmsec    %s    %s    %s    %s
        // 0: [SetName]
        // 1: DateTime
        // 2: Lv1
        // 3: Depth (Lv2)
        // 4: InspTime
        // 5: FuncName
        // 6: Mode
        // 7: Result
        // 8: DataMsg

        SetStr := Fields[0]; // e.g. [Set1]
        SetStr := StringReplace(SetStr, '[', '', [rfReplaceAll]);
        SetStr := StringReplace(SetStr, ']', '', [rfReplaceAll]);
        StrPLCopy(Rec.SetName, SetStr, High(Rec.SetName));

        try
          Rec.Time := StrToDateTime(Fields[1]);
        except
          Rec.Time := Now;
        end;

        Rec.Lv1 := StrToIntDef(Fields[2], 0);
        Rec.Lv2 := StrToIntDef(Fields[3], 0);

        SetStr := Fields[4];
        SetStr := StringReplace(SetStr, 'msec', '', [rfIgnoreCase]);
        Rec.InspTime := StrToIntDef(SetStr, -1);

        StrPLCopy(Rec.FuncName, Fields[5], High(Rec.FuncName));
        StrPLCopy(Rec.Mode, Fields[6], High(Rec.Mode));
        StrPLCopy(Rec.Result, Fields[7], High(Rec.Result));

        if Fields.Count > 7 then
          StrPLCopy(Rec.DataMsg, Fields[8], High(Rec.DataMsg));
          
        AddLogItem(Rec);
      end;
    end;
  finally
    LogLines.Free;
    Fields.Free;
  end;
end;

end.
