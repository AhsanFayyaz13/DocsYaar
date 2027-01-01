package com.docsyaar.docs_yaar;
import android.app.*;
import android.os.Bundle;
import android.content.Intent;
import android.net.Uri;
import android.webkit.*;
import android.widget.*;
import android.util.AtomicFile;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;

@SuppressWarnings("deprecation")
public class OfficeActivity extends Activity {
  static final String HOST="lab.invalid";
  static final String[] EXT={"docx","xlsx","pptx","doc","xls","ppt"};
  static final String[] MIME={"application/vnd.openxmlformats-officedocument.wordprocessingml.document","application/vnd.openxmlformats-officedocument.spreadsheetml.sheet","application/vnd.openxmlformats-officedocument.presentationml.presentation","application/msword","application/vnd.ms-excel","application/vnd.ms-powerpoint"};
  final ExecutorService io=Executors.newSingleThreadExecutor();
  volatile byte[] input,copy;
  volatile int index;
  Uri original;
  volatile byte[] revision;
  String key;
  boolean replaced;
  boolean previewingDraft;
  WebView web;
  File staged;
  AtomicFile draft;
  boolean choosing;
  String title;
  @Override public void onCreate(Bundle state){
    super.onCreate(state);
    Intent intent=getIntent();
    index=Arrays.asList(EXT).indexOf(intent.getStringExtra("type"));
    key=intent.getStringExtra("key");
    if(index<0||key==null||!key.matches("sample|[a-f0-9]{64}")){finish();return;}
    title=intent.getStringExtra("name");
    if(title==null)title="Document";
    if(!title.toLowerCase(Locale.ROOT).endsWith("."+EXT[index]))title+="."+EXT[index];
    String uri=intent.getStringExtra("source");
    original=uri==null?null:Uri.parse(uri);
    revision=intent.getByteArrayExtra("revision");
    if(state!=null&&state.getBoolean("replaced")){
      replaced=true;
      revision=state.getByteArray("revision");
      key=state.getString("key");
    }
    draft=draftFor(key);
    staged=new File(getNoBackupFilesDir(),intent.getStringExtra("file"));
    choosing=state!=null&&state.getBoolean("choosing");
    setResult(RESULT_OK);
    TextView wait=new TextView(this);
    wait.setText("Opening "+title);
    wait.setGravity(17);
    setContentView(wait);
    if(choosing)return;
    if(OfficeImport.legacy(EXT[index])){load(false);return;}
    if(draft.getBaseFile().exists()||new File(draft.getBaseFile()+".bak").exists()){
      new AlertDialog.Builder(this).setTitle("Preview draft?").setMessage(title)
        .setPositiveButton("Preview draft",(d,i)->load(true))
        .setNegativeButton("Discard draft",(d,i)->{draft.delete();load(false);})
        .setNeutralButton("Cancel",(d,i)->finish()).setOnCancelListener(d->finish()).show();
    }else load(false);
  }
  void load(boolean resume){
    previewingDraft=resume;
    io.execute(()->{
      try(InputStream in=resume?draft.openRead():replaced?getContentResolver().openInputStream(original):new FileInputStream(staged)){
        input=OfficeImport.read(in,EXT[index],getCacheDir());
        runOnUiThread(()->{if(!isDestroyed())launch();});
      }catch(Exception e){runOnUiThread(()->{previewFailure();});}
    });
  }
  void previewFailure(){
    if(isFinishing()||isDestroyed())return;
    // Never replace a recovery preview or a newly saved revision with the old input.
    if(previewingDraft||replaced||OfficeImport.legacy(EXT[index])){
      note(previewingDraft?"Cannot preview draft. Draft kept.":"Could not open document");
    }else setResult(RESULT_CANCELED);
    finish();
  }
  void note(String msg){Toast.makeText(this,msg,Toast.LENGTH_LONG).show();}
  @Override protected void onSaveInstanceState(Bundle out){
    out.putBoolean("choosing",choosing);
    out.putBoolean("replaced",replaced);
    out.putByteArray("revision",revision);
    out.putString("key",key);
    super.onSaveInstanceState(out);
  }
  @Override protected void onActivityResult(int request,int result,Intent data){
    super.onActivityResult(request,result,data);
    if(request!=2||!choosing)return;
    choosing=false;
    Uri uri=result==RESULT_OK && data!=null?data.getData():null;
    io.execute(()->{
      String message="Draft kept";
      if(uri!=null&&!uri.equals(original)&&"content".equals(uri.getScheme())){
        try(InputStream in=draft.openRead();OutputStream out=getContentResolver().openOutputStream(uri,"wt")){
          byte[] buf=new byte[32768];
          for(int n;(n=in.read(buf))!=-1;)out.write(buf,0,n);
          message="Copy saved";
        }catch(Exception e){message="Write failed";}
      }
      String msg=message;
      runOnUiThread(()->{
        if(isDestroyed())return;
        if(web==null){note(msg);load(true);}
        else done(msg,true);
      });
    });
  }
  void done(String msg,boolean ok){
    runOnUiThread(()->{if(web!=null)web.evaluateJavascript("window.saved('"+msg+"',"+ok+")",null);});
  }
  AtomicFile draftFor(String identity){
    return new AtomicFile(new File(getNoBackupFilesDir(),identity+"-"+EXT[index]+".office.draft"));
  }
  void saveCopy(){
    choosing=true;
    try{
      startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT)
        .setType(MIME[index]).addCategory(Intent.CATEGORY_OPENABLE)
        .putExtra(Intent.EXTRA_LOCAL_ONLY,true)
        .putExtra(Intent.EXTRA_TITLE,"Copy - "+title),2);
    }catch(Exception e){choosing=false;done("Draft kept",true);}
  }
  void chooseSave(){
    boolean writable=false;
    for(android.content.UriPermission grant:getContentResolver().getPersistedUriPermissions()){
      if(grant.getUri().equals(original)&&grant.isWritePermission()){writable=true;break;}
    }
    AlertDialog.Builder dialog=new AlertDialog.Builder(this).setTitle(title)
      .setNegativeButton("Save a copy",(d,i)->saveCopy())
      .setNeutralButton("Cancel",(d,i)->done("Draft kept",true))
      .setOnCancelListener(d->done("Draft kept",true));
    if(writable){
      dialog.setMessage("Replace this file with your edits? DocsYaar keeps a first-save backup. Some formatting may change.")
        .setPositiveButton("Save original",(d,i)->replaceOriginal());
    }else dialog.setMessage("Read-only access. Reopen with Browse for write access or save a copy.");
    dialog.show();
  }
  // Match documentKey in document_picker.dart using the normalized working bytes.
  static String hexDigest(byte[] data){
    StringBuilder value=new StringBuilder();
    for(byte b:SafeSave.digest().digest(data))value.append(String.format(Locale.ROOT,"%02x",b));
    return value.toString();
  }
  void replaceOriginal(){
    io.execute(()->{
      try{
        byte[] bytes=input;
        byte[] normalized=OfficeImport.read(new ByteArrayInputStream(bytes),EXT[index],getCacheDir());
        String nextKey=hexDigest((original.toString()+"\n"+hexDigest(normalized)).getBytes(java.nio.charset.StandardCharsets.UTF_8));
        AtomicFile nextDraft=draftFor(nextKey);
        if(!key.equals(nextKey)&&(nextDraft.getBaseFile().exists()||new File(nextDraft.getBaseFile()+".bak").exists()))
          throw new IOException("A draft exists for that revision. Save a copy first.");
        FileActionsKt.saveOriginal(this,original,revision,bytes);
        revision=SafeSave.digest().digest(bytes);
        replaced=true;
        key=nextKey;
        draft.delete();
        draft=nextDraft;
        done("Original saved",true);
      }catch(Exception e){
        runOnUiThread(()->{
          if(isDestroyed())return;
          note(e instanceof IOException?e.getMessage():"Cannot replace original. Save a copy.");
          done("Original save failed. Draft kept",true);
        });
      }
    });
  }
  public class Transfer {
    private boolean editing;
    private boolean enteredEdit;
    @JavascriptInterface public boolean hasOriginal(){
      return !OfficeImport.legacy(EXT[index]) && original!=null && "content".equals(original.getScheme()) && revision!=null && revision.length==32;
    }
    @JavascriptInterface public String filename(){return title;}
    @JavascriptInterface public synchronized void setEditing(boolean enabled){
      editing=enabled && !OfficeImport.legacy(EXT[index]);
      enteredEdit|=editing;
    }
    ByteArrayOutputStream buffer=new ByteArrayOutputStream();
    @JavascriptInterface public synchronized boolean chunk(int offset,String data){
      if(offset==0)buffer.reset();
      if(!editing||copy!=null||offset!=buffer.size()||data.length()>65536)return false;
      byte[] block;
      try{block=android.util.Base64.decode(data,0);}catch(IllegalArgumentException e){return false;}
      if(offset+block.length>OfficeImport.MAX_BYTES)return false;
      buffer.write(block,0,block.length);
      return true;
    }
    @JavascriptInterface public synchronized void finish(String mode){
      if(!editing||copy!=null||buffer.size()==0)return;
      copy=buffer.toByteArray();buffer=new ByteArrayOutputStream();
      io.execute(()->{
        try{
          String format=EXT[index];
          byte[] clean=OfficeImport.read(new ByteArrayInputStream(copy),format,getCacheDir());
          copy=ExportRepair.apply(input,clean,format);
          if(copy!=clean)OfficeImport.read(new ByteArrayInputStream(copy),format,getCacheDir());
          FileOutputStream out=draft.startWrite();
          try{out.write(copy);draft.finishWrite(out);}
          catch(Exception e){draft.failWrite(out);throw e;}
          input=copy;
          copy=null;
          runOnUiThread(()->{
            if(isDestroyed())return;
            if("leave".equals(mode)){web.evaluateJavascript("window.draftReady()",null);return;}
            if("choose".equals(mode)&&hasOriginal())chooseSave();
            else if("copy".equals(mode))saveCopy();
            else done("Draft saved",true);
          });
        }catch(Exception e){
          copy=null;
          done("Section membership changed".equals(e.getMessage())?"Keep slide order":"Save failed",false);
        }
      });
    }
    @JavascriptInterface public void confirmExit(){
      runOnUiThread(()->new AlertDialog.Builder(OfficeActivity.this)
        .setMessage("The latest changes could not be saved. Leave without them?")
        .setNegativeButton("Stay",null)
        .setPositiveButton("Leave",(d,i)->OfficeActivity.this.finish()).show());
    }
    @JavascriptInterface public void close(){runOnUiThread(OfficeActivity.this::onBackPressed);}
    @JavascriptInterface public synchronized void previewFailed(){
      if(enteredEdit)return;
      runOnUiThread(OfficeActivity.this::previewFailure);
    }
    @JavascriptInterface public void exitEditor(){runOnUiThread(OfficeActivity.this::finish);}
  }
  WebResourceResponse serve(Uri uri){
    String p=uri.getPath();
    if("https".equals(uri.getScheme())&&HOST.equals(uri.getAuthority())&&p!=null&&!p.contains("..")&&!p.contains("\\")){
      // This offline prototype packages no third-party editor plugins.
      if(p.equals("/vendor/plugins.json")){
        byte[] json="{\"pluginsData\":[],\"uri\":\"\"}".getBytes(java.nio.charset.StandardCharsets.UTF_8);
        return new WebResourceResponse("application/json","UTF-8",new ByteArrayInputStream(json));
      }
      if(p.equals("/reading-part") && "docx".equals(EXT[index])){
        try{
          Map<String,String> headers=new HashMap<>();
          headers.put("Cache-Control","no-store");
          headers.put("X-Content-Type-Options","nosniff");
          return new WebResourceResponse("text/plain","UTF-8",200,"OK",headers,
              new ByteArrayInputStream(OfficeImport.readingPart(input)));
        }catch(IOException ignored){
          return new WebResourceResponse("text/plain","UTF-8",404,"Unavailable",Collections.emptyMap(),new ByteArrayInputStream(new byte[0]));
        }
      }
      if(p.equals("/input."+EXT[index])){
        byte[] data=input;
        if("docx".equals(EXT[index]) && "1".equals(uri.getQueryParameter("view")))
          data=OfficeImport.wordPreview(data);
        return new WebResourceResponse(MIME[index],null,new ByteArrayInputStream(data));
      }
      String ext=p.substring(p.lastIndexOf('.')+1);
      String mime=MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext);
      if(ext.equals("wasm"))mime="application/wasm";
      if(ext.equals("js"))mime="application/javascript";
      if(mime==null)mime="application/octet-stream";
      try{return new WebResourceResponse(mime,null,getAssets().open("office/"+p.substring(1).replace("//","/")));}catch(IOException ignored){}
    }
    return new WebResourceResponse("text/plain","UTF-8",404,"Missing",Collections.emptyMap(),new ByteArrayInputStream(new byte[0]));
  }
  void launch(){
    web=new WebView(this);
    WebSettings s=web.getSettings();
    s.setAllowContentAccess(false);s.setAllowFileAccess(false);
    s.setBlockNetworkLoads(true);s.setJavaScriptEnabled(true);s.setDomStorageEnabled(true);
    s.setCacheMode(WebSettings.LOAD_NO_CACHE);
    web.addJavascriptInterface(new Transfer(),"Office");
    web.setWebChromeClient(new WebChromeClient(){
      public boolean onConsoleMessage(ConsoleMessage m){
        if(original==null && "Document ready".equals(m.message()))android.util.Log.i("DocsYaar","Sample ready");
        return true;
      }
    });
    web.setWebViewClient(new WebViewClient(){
      public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest r){return serve(r.getUrl());}
      public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){
        return r.isForMainFrame()||!HOST.equals(r.getUrl().getAuthority());
      }
    });
    FrameLayout frame=new FrameLayout(this);
    frame.setFitsSystemWindows(true);frame.addView(web);setContentView(frame);
    web.loadUrl("https://"+HOST+"/index.html#"+EXT[index]);
  }
  @Override public void onBackPressed(){
    if(web==null){finish();return;}
    web.evaluateJavascript("typeof window.leave==='function' && (window.leave(),true)",v->{
      if(!"true".equals(v))finish();
    });
  }
  @Override protected void onPause(){
    if(web!=null&&!choosing)web.evaluateJavascript("window.flushDraft?.()",null);
    super.onPause();
  }
  @Override public void onDestroy(){
    if(web!=null){web.destroy();web=null;}
    if(isFinishing()&&staged!=null)staged.delete();
    io.shutdown();super.onDestroy();
  }
}
