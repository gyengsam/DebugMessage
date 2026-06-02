object fmDebugTreeView: TfmDebugTreeView
  Left = 0
  Top = 0
  Caption = 'Debug History'
  ClientHeight = 394
  ClientWidth = 1000
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Tahoma'
  Font.Style = []
  Position = poScreenCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  TextHeight = 13
  object LabelStatus: TLabel
    Left = 0
    Top = 381
    Width = 1000
    Height = 13
    Align = alBottom
    Caption = 'Initializing Pipe...'
    ExplicitWidth = 82
  end
  object PageControl1: TPageControl
    Left = 0
    Top = 0
    Width = 1000
    Height = 381
    Align = alClient
    TabOrder = 0
    ExplicitTop = 5
  end
  object PopupMenu1: TPopupMenu
    Left = 250
    Top = 150
    object MenuLoadLog: TMenuItem
      Caption = 'Load Log File'
      OnClick = MenuLoadLogClick
    end
    object MenuCopyText: TMenuItem
      Caption = 'Copy to Clipboard'
      OnClick = MenuCopyTextClick
    end
    object MenuCopyRow: TMenuItem
      Caption = 'Copy Entire Row'
      OnClick = MenuCopyRowClick
    end
    object N1: TMenuItem
      Caption = '-'
    end
    object MenuClearLog: TMenuItem
      Caption = 'Clear Log'
      OnClick = MenuClearLogClick
    end
  end
  object OpenDialog1: TOpenDialog
    DefaultExt = '.log'
    Filter = 'Log files (*.log)|*.log|All files (*.*)|*.*'
    Title = 'Open Log File'
    Left = 320
    Top = 150
  end
end
