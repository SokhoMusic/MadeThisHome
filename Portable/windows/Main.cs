using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Web.Script.Serialization;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;

class Home: Form {
    const string Repo="https://github.com/SokhoMusic/MadeThisHome/";
    static readonly string folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"MadeThisHome");
    static readonly string file=Path.Combine(folder,"session.bin");
    readonly WebView2 view=new WebView2{Dock=DockStyle.Fill};
    readonly HttpClient client=new HttpClient(new HttpClientHandler {AllowAutoRedirect=false}) {Timeout=TimeSpan.FromSeconds(18)};
    readonly JavaScriptSerializer json=new JavaScriptSerializer{MaxJsonLength=16000000};
    TcpListener listener;
    string token="";
    [STAThread] static void Main(){
        ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
        Application.EnableVisualStyles();
        Application.Run(new Home());
    }
    static string Asset(string name){
        using(var r=new StreamReader(typeof(Home).Assembly.GetManifestResourceStream(name)))return r.ReadToEnd();
    }
    public Home(){
        Text="Made This Home"; Width=1120; Height=790; MinimumSize=new Size(430,540);
        Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        AutoScaleMode=AutoScaleMode.Dpi; StartPosition=FormStartPosition.CenterScreen;
        Controls.Add(view);
        FormClosing+=(s,e)=>CancelLogin();
        Shown+=async(s,e)=>{
            try{
                Directory.CreateDirectory(folder);
                if(File.Exists(file)){
                    try{token=Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(file),null,DataProtectionScope.CurrentUser));}
                    catch(CryptographicException){File.Delete(file);}
                }
                var env=await CoreWebView2Environment.CreateAsync(null,Path.Combine(folder,"Browser"));
                await view.EnsureCoreWebView2Async(env);
                var web=view.CoreWebView2;
                web.Settings.AreDevToolsEnabled=false;
                web.Settings.AreDefaultContextMenusEnabled=false;
                web.Settings.IsStatusBarEnabled=false;
                web.NewWindowRequested+=(o,a)=>a.Handled=true;
                const string appUrl="https://local.madethis.invalid/";
                web.AddWebResourceRequestedFilter("*",CoreWebView2WebResourceContext.All);
                web.WebResourceRequested+=(o,a)=>{
                    bool local=a.Request.Uri==appUrl;
                    var bytes=Encoding.UTF8.GetBytes(local?Asset("app.html"):"");
                    a.Response=env.CreateWebResourceResponse(new MemoryStream(bytes),local?200:404,local?"OK":"Not Found","Content-Type: text/html; charset=utf-8\r\nCache-Control: no-store");
                };
                web.NavigationStarting+=(o,a)=>a.Cancel=a.Uri!=appUrl;
                web.WebMessageReceived+=Message;
                web.Navigate(appUrl);
            }catch(Exception ex){
                MessageBox.Show("Проверьте установку Microsoft Edge WebView2 Runtime.\n"+ex.Message,Text);Close();
            }
        };
    }
    static void Open(string url){Process.Start(new ProcessStartInfo(url){UseShellExecute=true});}
    void CancelLogin(){listener?.Stop();listener=null;}
    async Task Login(){
        CancelLogin();
        var srv=new TcpListener(IPAddress.Loopback,8765);
        listener=srv;
        string state=Guid.NewGuid().ToString("N");
        try{
            srv.Start();
            Open("https://oauth.yandex.ru/authorize?response_type=token&client_id=__CLIENT__&redirect_uri=http%3A%2F%2F127.0.0.1%3A8765%2Fcallback&state="+state);
            var timeout=Task.Delay(180000);
            while(listener==srv){
                var pending=srv.AcceptTcpClientAsync();
                if(await Task.WhenAny(pending,timeout)!=pending)throw new TimeoutException();
                using(var conn=await pending){
                    var stream=conn.GetStream();
                    var read=ReadRequest(stream);
                    if(await Task.WhenAny(read,Task.Delay(3500))!=read)continue;
                    var body=await read;
                    if(body==null)continue;
                    bool done=body.Length>0;
                    if(done){
                        var obj=json.Deserialize<Dictionary<string,string>>(body);
                        if(listener!=srv||obj["state"]!=state)continue;
                        string value=obj["token"];
                        if(!Regex.IsMatch(value,"^[a-zA-Z0-9._~+/=-]{10,4096}$"))throw new IOException();
                        File.WriteAllBytes(file,ProtectedData.Protect(Encoding.UTF8.GetBytes(value),null,DataProtectionScope.CurrentUser));
                        token=value;
                    }
                    byte[] response=Encoding.UTF8.GetBytes("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"+(done?"":Asset("callback.html")));
                    await stream.WriteAsync(response,0,response.Length);
                    if(done)return;
                }
            }
            throw new IOException();
        }finally{srv.Stop();if(listener==srv)listener=null;}
    }
    static async Task<string> ReadRequest(NetworkStream stream){
        byte[] buf=new byte[16384];int n=0;
        while(n<buf.Length){
            int count=await stream.ReadAsync(buf,n,buf.Length-n);
            if(count==0)return null;
            n+=count;
            string text=Encoding.ASCII.GetString(buf,0,n);
            int end=text.IndexOf("\r\n\r\n");
            if(end<0)continue;
            string header=text.Substring(0,end);
            if(!header.ToLowerInvariant().Contains("\r\nhost: 127.0.0.1:8765"))return null;
            if(header.StartsWith("GET /callback "))return "";
            if(!header.StartsWith("POST /complete "))return null;
            var size=Regex.Match(header,@"(?i)\r\ncontent-length: *(\d+)");
            int length;
            if(!int.TryParse(size.Groups[1].Value,out length)||length<1||length>8192)return null;
            if(n>=end+4+length)return text.Substring(end+4,length);
        }
        return null;
    }
    async void Message(object sender,CoreWebView2WebMessageReceivedEventArgs args){
        if(args.Source!="https://local.madethis.invalid/")return;
        int id=0,code=200;string data="";
        try{
            var req=json.Deserialize<Dictionary<string,object>>(args.TryGetWebMessageAsString());
            id=(int)req["id"];
            string path=(string)req["path"];
            switch(path){
                case "login": await Login(); data="ok";break;
                case "start":data=token.Length>0?"ok":"";break;
                case "cancel":CancelLogin();break;
                case "logout":CancelLogin();token="";File.Delete(file);break;
                case "download":Open(Repo+"releases/latest/download/MadeThisHome-Windows.zip");break;
                default:
                    bool version=path=="version";
                    if(!version&&!Regex.IsMatch(path,@"^(user/info|devices/[a-zA-Z0-9_-]{1,128}|scenarios/[a-zA-Z0-9_-]+/actions)$"))throw new IOException();
                    var url=version?"https://raw.githubusercontent.com/SokhoMusic/MadeThisHome/main/Updates/windows.txt":"https://api.iot.yandex.net/v1.0/"+path;
                    bool post=path.EndsWith("/actions");
                    using(var msg=new HttpRequestMessage(post?HttpMethod.Post:HttpMethod.Get,url)){
                        if(!version)msg.Headers.Authorization=new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer",token);
                        if(post)msg.Content=new StringContent(json.Serialize(req["body"]),Encoding.UTF8,"application/json");
                        using(var result=await client.SendAsync(msg)){
                            code=(int)result.StatusCode;
                            if(result.IsSuccessStatusCode)data=await result.Content.ReadAsStringAsync();
                        }
                    }
                    break;
            }
        }catch(Exception){code=0;}
        if(!IsDisposed&&view.CoreWebView2!=null)view.CoreWebView2.PostWebMessageAsJson(json.Serialize(new object[]{id,code,data}));
    }
}
