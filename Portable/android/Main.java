package home.madethis.mobile;

import android.app.*;
import android.os.*;
import android.content.*;
import android.net.Uri;
import android.webkit.*;
import android.security.keystore.*;
import android.util.Base64;
import java.io.*;
import java.net.*;
import java.util.*;
import java.util.concurrent.*;
import java.security.*;
import javax.crypto.*;
import javax.crypto.spec.*;
import org.json.*;

public class Main extends Activity {
    WebView view;
    final ExecutorService work=Executors.newSingleThreadExecutor();
    volatile ServerSocket auth;
    volatile String token="";
    static final String ORIGIN="https://local.madethis.invalid/";
    static final String REPO="https://github.com/SokhoMusic/MadeThisHome/";
    static final String CLIENT="__CLIENT__";
    static final String KEY="mth-login";
    SharedPreferences prefs;

    String read(InputStream in) throws IOException {
        try(InputStream src=in; ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] b=new byte[8192];int n;
            while((n=src.read(b))!=-1) out.write(b,0,n);
            return out.toString("UTF-8");
        }
    }
    SecretKey key() throws Exception {
        KeyStore store=KeyStore.getInstance("AndroidKeyStore");store.load(null);
        if(store.containsAlias(KEY))return (SecretKey)store.getKey(KEY,null);
        KeyGenerator generator=KeyGenerator.getInstance("AES","AndroidKeyStore");
        generator.init(new KeyGenParameterSpec.Builder(KEY,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes("GCM").setEncryptionPaddings("NoPadding").build());
        return generator.generateKey();
    }
    synchronized void save(String value)throws Exception {
        if(value.isEmpty()){token="";prefs.edit().clear().commit();return;}
        Cipher c=Cipher.getInstance("AES/GCM/NoPadding");c.init(Cipher.ENCRYPT_MODE,key());
        prefs.edit().putString("iv",Base64.encodeToString(c.getIV(),2))
            .putString("value",Base64.encodeToString(c.doFinal(value.getBytes("UTF-8")),2)).commit();
        token=value;
    }
    void restore()throws Exception{
        if(!prefs.contains("value"))return;
        Cipher c=Cipher.getInstance("AES/GCM/NoPadding");
        c.init(Cipher.DECRYPT_MODE,key(),new GCMParameterSpec(128,Base64.decode(prefs.getString("iv",""),2)));
        token=new String(c.doFinal(Base64.decode(prefs.getString("value",""),2)),"UTF-8");
    }
    public void onCreate(Bundle b){
        super.onCreate(b);
        prefs=getSharedPreferences("secure",MODE_PRIVATE);
        try{restore();}catch(Exception e){prefs.edit().clear().apply();}
        view=new WebView(this);setContentView(view);
        view.setOnApplyWindowInsetsListener((v,i)->{
            v.setPadding(i.getSystemWindowInsetLeft(),i.getSystemWindowInsetTop(),i.getSystemWindowInsetRight(),i.getSystemWindowInsetBottom());
            return i.consumeSystemWindowInsets();
        });
        WebSettings s=view.getSettings();s.setJavaScriptEnabled(true);s.setDomStorageEnabled(true);
        s.setAllowFileAccess(false);s.setAllowContentAccess(false);
        view.setWebViewClient(new WebViewClient(){
            public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return true;}
            public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest r){
                return new WebResourceResponse("text/plain","utf-8",new ByteArrayInputStream(new byte[0]));
            }
        });
        view.addJavascriptInterface(new Bridge(),"Native");
        try{view.loadDataWithBaseURL(ORIGIN,read(getAssets().open("app.html")),"text/html","utf-8",null);}
        catch(Exception e){finish();}
    }
    public void onDestroy(){cancel();work.shutdownNow();view.destroy();super.onDestroy();}
    void send(int id,int code,String data){
        String js="receive("+id+","+code+","+JSONObject.quote(data)+")";
        runOnUiThread(()->{if(!isDestroyed())view.evaluateJavascript(js,null);});
    }
    void open(String url){runOnUiThread(()->{try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(url)));}catch(Exception e){cancel();}});}
    synchronized void cancel(){try{if(auth!=null)auth.close();}catch(Exception ignored){}auth=null;}
    String line(InputStream in)throws Exception{
        StringBuilder b=new StringBuilder();
        for(int n=0;n<8192;n++){int x=in.read();if(x<0)throw new EOFException();if(x==10)return b.toString().trim();b.append((char)x);}
        throw new IOException();
    }
    void login(int id){
        String state=UUID.randomUUID().toString();
        try(ServerSocket server=new ServerSocket(8765,5,InetAddress.getByName("127.0.0.1"))){
            auth=server;
            open("https://oauth.yandex.ru/authorize?response_type=token&client_id="+CLIENT+"&redirect_uri=http%3A%2F%2F127.0.0.1%3A8765%2Fcallback&state="+state);
            long until=System.currentTimeMillis()+180000;
            while(System.currentTimeMillis()<until){
                server.setSoTimeout((int)Math.max(1,until-System.currentTimeMillis()));
                try(Socket socket=server.accept()){
                    socket.setSoTimeout(3000);
                    InputStream in=socket.getInputStream();
                    String first=line(in);int size=0;boolean host=false;
                    for(int i=0;i<64;i++){
                        String h=line(in).toLowerCase(Locale.ROOT);if(h.isEmpty())break;
                        if(h.equals("host: 127.0.0.1:8765"))host=true;
                        if(h.startsWith("content-length:"))size=Integer.parseInt(h.substring(15).trim());
                    }
                    if(!host)continue;
                    String html="";boolean done=false;
                    if(first.startsWith("GET /callback "))html=read(getAssets().open("callback.html"));
                    else if(first.startsWith("POST /complete ")&&size>0&&size<8192){
                        byte[] bytes=new byte[size];new DataInputStream(in).readFully(bytes);
                        JSONObject obj=new JSONObject(new String(bytes,"UTF-8"));
                        if(!state.equals(obj.optString("state")))continue;
                        String val=obj.optString("token");
                        if(!val.matches("[A-Za-z0-9._~+/=-]{10,4096}"))throw new IOException();
                        synchronized(this){if(server!=auth)return;save(val);}done=true;
                    }else continue;
                    socket.getOutputStream().write(("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"+html).getBytes("UTF-8"));
                    if(done){send(id,200,"ok");return;}
                }catch(SocketTimeoutException|EOFException ignored){}
            }
        }catch(Exception ignored){}
        send(id,0,"");
    }
    public class Bridge {
        @JavascriptInterface public void postMessage(String raw){
            try{
                JSONObject req=new JSONObject(raw);
                int id=req.getInt("id");String path=req.getString("path");
                if(path.equals("login")){new Thread(()->login(id)).start();return;}
                if(path.equals("cancel")){cancel();send(id,200,"");return;}
                work.execute(()->{
                    try{
                        if(path.equals("logout")){cancel();save("");send(id,200,"");return;}
                        if(path.equals("start")){send(id,200,token.isEmpty()?"":"ok");return;}
                        if(path.equals("download")){open(REPO+"releases/latest/download/MadeThisHome.apk");send(id,200,"");return;}
                        boolean version=path.equals("version");
                        if(!version&&!path.matches("user/info|devices/[a-zA-Z0-9_-]{1,128}|scenarios/[a-zA-Z0-9_-]+/actions"))throw new IOException();
                        URL url=new URL(version?"https://raw.githubusercontent.com/SokhoMusic/MadeThisHome/main/Updates/android.txt":"https://api.iot.yandex.net/v1.0/"+path);
                        HttpURLConnection c=(HttpURLConnection)url.openConnection();
                        c.setInstanceFollowRedirects(false);c.setConnectTimeout(10000);c.setReadTimeout(15000);
                        if(!version)c.setRequestProperty("Authorization","Bearer "+token);
                        if(path.endsWith("/actions")){
                            c.setDoOutput(true);c.setRequestMethod("POST");c.setRequestProperty("Content-Type","application/json");
                            try(OutputStream out=c.getOutputStream()){out.write(req.getJSONObject("body").toString().getBytes("UTF-8"));}
                        }
                        int code=c.getResponseCode();
                        send(id,code,code>=200&&code<300?read(c.getInputStream()):"");c.disconnect();
                    }catch(Exception e){send(id,0,"");}
                });
            }catch(Exception ignored){}
        }
    }
}
