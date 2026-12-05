using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

class Target : Form {
    class Input : TextBox {
        [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
        [DllImport("user32.dll")] static extern short GetKeyState(int key);
        void Trace(string what) {
            File.AppendAllText(Environment.GetEnvironmentVariable("SPEECH_EVENTS"), DateTime.UtcNow.ToString("O")+" "+what+" textLength="+TextLength+" caret="+SelectionStart+" sequence="+GetClipboardSequenceNumber()+Environment.NewLine);
        }
        protected override void WndProc(ref Message m) {
            string what=null;
            if (m.Msg==0x302) what="WM_PASTE";
            if (m.Msg==0x102) what="WM_CHAR";
            if (m.Msg==0x10f || m.Msg==0x10d || m.Msg==0x10e) what="WM_IME_COMPOSITION_"+m.Msg;
            if (m.Msg==0x100 || m.Msg==0x101) {
                var vk=(int)m.WParam;
                if (vk==0x56 && GetKeyState(0x11)<0) what="CTRL_V";
                if (vk==0xe7) what="VK_PACKET";
                if (vk==0x11 || vk==0xa2 || vk==0xa3) what="CTRL_MODIFIER";
                if(what!=null) what += m.Msg==0x100 ? "_DOWN" : "_UP";
            }
            if(what!=null) Trace(what);
            if (m.Msg==0x302 && Environment.GetEnvironmentVariable("SPEECH_ACCEPT_PASTE")=="0") {
                Trace("PASTE_NOT_SUPPORTED");
                m.Result=IntPtr.Zero;
                return;
            }
            base.WndProc(ref m);
        }
        protected override void OnTextChanged(EventArgs e) { base.OnTextChanged(e);Trace("TEXT_CHANGED"); }
    }
    [STAThread] static void Main() {
        var form=new Target();
        form.Text="Dianmo disposable speech";
        form.SetBounds(90,50,700,350);
        var edit=new Input(){Multiline=true,Dock=DockStyle.Fill};
        if (Environment.GetEnvironmentVariable("SPEECH_DISABLE_IME")=="1" || Environment.GetEnvironmentVariable("SPEECH_ACCEPT_PASTE")=="0") {
            form.ImeMode=ImeMode.Disable;
            edit.ImeMode=ImeMode.Disable;
        }
        form.Controls.Add(edit);
        form.Shown+=(s,e)=>edit.Focus();
        Application.Run(form);
    }
}
