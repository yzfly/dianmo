param([string]$Ready)
Add-Type -AssemblyName System.Windows.Forms
$form=New-Object Windows.Forms.Form
$form.Text='Dianmo clipboard fixture'
$form.StartPosition='Manual'
$form.Left=70; $form.Top=60; $form.Width=400; $form.Height=220
foreach($isPassword in @($false,$true)) {
  $field=New-Object Windows.Forms.TextBox
  $field.Name=if ($isPassword) {'password'}else{'normal'}
  $field.Text="Synthetic QA $($field.Name)"
  $field.UseSystemPasswordChar=$isPassword
  $field.Left=10; $field.Top=if ($isPassword) {80}else{20};$field.Width=320
  $field.Add_KeyDown({
    param($sender,$e)
    if ($e.Control -and $e.KeyCode -eq 'C') {
      [Windows.Forms.Clipboard]::SetText($sender.Text)
      Add-Content "$Ready.copy" $sender.Name
      $e.SuppressKeyPress=$true
    }
  })
  $form.Controls.Add($field)
}
$form.Add_Shown({Set-Content $Ready $form.Handle.ToInt64()})
[Windows.Forms.Application]::Run($form)
