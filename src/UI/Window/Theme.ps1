# Window / Theme: colours, fonts and how to build each kind of control.

function C([string]$Hex) { [Drawing.ColorTranslator]::FromHtml($Hex) }
$Col = @{
    Back = C '#0d1117'; Panel = C '#161b22'; Line = C '#30363d'; Text = C '#e6edf3'; Dim = C '#8b949e'
    Accent = C '#22d3ee'; AccentDark = C '#0e7490'; Green = C '#3fb950'; Red = C '#f85149'; Yellow = C '#d29922'
    RowAlt = C '#11161d'; Select = C '#1f2a37'
}
$FontBase  = New-Object Drawing.Font('Segoe UI', 9.5)
$FontBold  = New-Object Drawing.Font('Segoe UI', 9.5, [Drawing.FontStyle]::Bold)
$FontTitle = New-Object Drawing.Font('Segoe UI Semibold', 16)
$FontBig   = New-Object Drawing.Font('Segoe UI Semibold', 20)
$FontSmall = New-Object Drawing.Font('Segoe UI', 8.5)

function New-Label([string]$Text, $Font = $FontBase, $Color = $Col.Text) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $Text; $l.Font = $Font; $l.ForeColor = $Color; $l.AutoSize = $true; $l.BackColor = [Drawing.Color]::Transparent
    $l.Margin = New-Object Windows.Forms.Padding(0, 6, 8, 0)
    $l
}

function New-Button([string]$Text, $BackColor, $ForeColor = $Col.Back, [int]$Width = 0) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $Text; $b.Font = $FontBold; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $BackColor; $b.ForeColor = $ForeColor; $b.Cursor = [Windows.Forms.Cursors]::Hand
    $b.AutoSize = $true; $b.AutoSizeMode = 'GrowAndShrink'; $b.Padding = New-Object Windows.Forms.Padding(12, 5, 12, 5)
    $b.Margin = New-Object Windows.Forms.Padding(0, 0, 8, 0)
    $b.Tag = @{ Back = $BackColor; Fore = $ForeColor }
    $b.add_EnabledChanged({ param($s) Set-ButtonLook $s })
    if ($Width -gt 0) { $b.AutoSize = $false; $b.Width = $Width; $b.Height = 34 }
    $b
}

function Set-ButtonLook($Button) {
    # Flat buttons keep their colour when disabled, so paint them grey to make it obvious.
    if ($Button.Enabled) { $Button.BackColor = $Button.Tag.Back; $Button.ForeColor = $Button.Tag.Fore }
    else { $Button.BackColor = $Col.Panel; $Button.ForeColor = C '#484f58' }
}

function Set-ButtonColors($Button, $Back, $Fore) {
    $Button.Tag = @{ Back = $Back; Fore = $Fore }
    Set-ButtonLook $Button
}

function New-Number([int]$Min, [int]$Max, [int]$Value) {
    $n = New-Object Windows.Forms.NumericUpDown
    $n.Minimum = $Min; $n.Maximum = $Max; $n.Value = $Value; $n.Width = 64
    $n.BackColor = $Col.Panel; $n.ForeColor = $Col.Text; $n.BorderStyle = 'FixedSingle'; $n.Font = $FontBase
    $n.Margin = New-Object Windows.Forms.Padding(0, 3, 14, 0)
    $n
}

function New-Grid {
    $g = New-Object Windows.Forms.DataGridView
    $g.Dock = 'Fill'; $g.BackgroundColor = $Col.Back; $g.BorderStyle = 'None'; $g.GridColor = $Col.Line
    $g.EnableHeadersVisualStyles = $false; $g.RowHeadersVisible = $false; $g.AllowUserToAddRows = $false
    $g.AllowUserToDeleteRows = $false; $g.AllowUserToResizeRows = $false; $g.SelectionMode = 'FullRowSelect'
    $g.MultiSelect = $false; $g.AutoSizeColumnsMode = 'Fill'; $g.CellBorderStyle = 'SingleHorizontal'
    $g.ColumnHeadersBorderStyle = 'None'; $g.ColumnHeadersHeight = 34; $g.ColumnHeadersHeightSizeMode = 'DisableResizing'
    $g.ColumnHeadersDefaultCellStyle.BackColor = $Col.Panel; $g.ColumnHeadersDefaultCellStyle.ForeColor = $Col.Dim
    $g.ColumnHeadersDefaultCellStyle.Font = $FontBold; $g.ColumnHeadersDefaultCellStyle.SelectionBackColor = $Col.Panel
    $g.DefaultCellStyle.BackColor = $Col.Back; $g.DefaultCellStyle.ForeColor = $Col.Text; $g.DefaultCellStyle.Font = $FontBase
    $g.DefaultCellStyle.SelectionBackColor = $Col.Select; $g.DefaultCellStyle.SelectionForeColor = $Col.Text
    $g.AlternatingRowsDefaultCellStyle.BackColor = $Col.RowAlt
    $g.RowTemplate.Height = 28
    $g
}

function Add-Column($Grid, [string]$Name, [string]$Header, [int]$Weight, [string]$Align = 'MiddleLeft') {
    $c = New-Object Windows.Forms.DataGridViewTextBoxColumn
    $c.Name = $Name; $c.HeaderText = $Header; $c.FillWeight = $Weight; $c.ReadOnly = $true
    $c.SortMode = 'NotSortable'; $c.DefaultCellStyle.Alignment = $Align
    [void]$Grid.Columns.Add($c)
}
