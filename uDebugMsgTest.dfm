object Form1: TForm1
  Left = 0
  Top = 0
  Caption = 'fmMain'
  ClientHeight = 441
  ClientWidth = 624
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  TextHeight = 15
  object Button1: TButton
    Left = 86
    Top = 23
    Width = 75
    Height = 25
    Caption = 'SendMsg1'
    TabOrder = 0
    OnClick = Button1Click
  end
  object Button2: TButton
    Left = 86
    Top = 62
    Width = 75
    Height = 25
    Caption = 'SendMsg2'
    TabOrder = 1
    OnClick = Button2Click
  end
  object Button3: TButton
    Left = 86
    Top = 103
    Width = 75
    Height = 25
    Caption = 'SendMsg3'
    TabOrder = 2
    OnClick = Button3Click
  end
  object edSetNo: TEdit
    Left = 8
    Top = 24
    Width = 57
    Height = 23
    TabOrder = 3
    Text = 'Set1'
  end
  object Button4: TButton
    Left = 192
    Top = 23
    Width = 75
    Height = 25
    Caption = 'SendMsgDll1'
    TabOrder = 4
    OnClick = Button4Click
  end
  object Button5: TButton
    Left = 192
    Top = 62
    Width = 75
    Height = 25
    Caption = 'SendMsgDll2'
    TabOrder = 5
    OnClick = Button5Click
  end
  object Button6: TButton
    Left = 192
    Top = 103
    Width = 75
    Height = 25
    Caption = 'SendMsgDll3'
    TabOrder = 6
    OnClick = Button6Click
  end
end
