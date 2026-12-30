package com.docsyaar.docs_yaar;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.regex.*;
import java.util.zip.*;
import javax.xml.parsers.*;
import org.w3c.dom.*;

final class ExportRepair {
  private static final String DOC="word/document.xml", PPT="ppt/presentation.xml",
      NOTES="ppt/notesMasters/_rels/notesMaster1.xml.rels";
  private static final int LIMIT=12*1024*1024;
  // Both packages have already passed OfficeImport before this call.
  private static Map<String,String> parts(byte[] zip,String main)throws IOException{
    Map<String,String> result=new HashMap<>();
    try(ZipInputStream in=new ZipInputStream(new ByteArrayInputStream(zip))){
      for(ZipEntry e;(e=in.getNextEntry())!=null;){
        String name=e.getName();
        if(name.startsWith("ppt/theme/"))result.put(name,"");
        if(!name.equals(main)&&!name.equals(NOTES))continue;
        ByteArrayOutputStream bytes=new ByteArrayOutputStream();
        transfer(in,bytes);
        result.put(name,bytes.toString("UTF-8"));
      }
    }
    if(!result.containsKey(main))throw new IOException("Missing main part");
    return result;
  }
  private static void transfer(InputStream in,OutputStream out)throws IOException{
    byte[] b=new byte[32768];int total=0;
    for(int n;(n=in.read(b))!=-1;){
      if((total+=n)>LIMIT)throw new IOException("Part exceeds limit");
      out.write(b,0,n);
    }
  }
  private static Document parse(String xml)throws Exception{
    if(xml.contains("<!DOCTYPE")||xml.contains("<!ENTITY")||xml.indexOf('\0')>=0)
      throw new IOException("Unsafe XML");
    DocumentBuilderFactory f=DocumentBuilderFactory.newInstance();
    f.setNamespaceAware(true);
    f.setExpandEntityReferences(false);
    DocumentBuilder b=f.newDocumentBuilder();
    b.setEntityResolver((id,url)->{throw new org.xml.sax.SAXException("External reference");});
    return b.parse(new org.xml.sax.InputSource(new StringReader(xml)));
  }
  private static List<String> ids(Document doc){
    NodeList slides=doc.getElementsByTagNameNS("http://schemas.openxmlformats.org/presentationml/2006/main","sldId");
    List<String> list=new ArrayList<>();
    for(int i=0;i<slides.getLength();i++)list.add(((Element)slides.item(i)).getAttribute("id"));
    return list;
  }
  private static String slides(String source,String xml)throws Exception{
    // The offline exporter moves notesMasterIdLst ahead of sldIdLst.
    String notes="<p:notesMasterIdLst>", end="</p:notesMasterIdLst>", last="</p:sldIdLst>";
    int first=xml.indexOf(notes), after=xml.indexOf(end), stop=xml.indexOf(last);
    if(first>=0&&first<stop&&after>first&&after<stop){
      after+=end.length();stop+=last.length();
      xml=xml.substring(0,first)+xml.substring(after,stop)+xml.substring(first,after)+xml.substring(stop);
    }
    // Keep the section extension only when the slide IDs still correspond.
    if(source.contains("<p14:sectionLst")&&!xml.contains("<p14:sectionLst")){
      Document original=parse(source), edited=parse(xml);
      if(!ids(original).equals(ids(edited)))throw new IOException("Section membership changed");
      int pos=source.indexOf("<p14:sectionLst");
      int start=source.lastIndexOf("<p:ext ",pos), finish=source.indexOf("</p:ext>",pos);
      if(start<0||finish<0)throw new IOException("Invalid section extension");
      String ext=source.substring(start,finish+8);
      if(!ext.contains("xmlns:p14=")||ext.contains("r:id="))throw new IOException("Unsupported section extension");
      int target=xml.lastIndexOf("</p:extLst>");
      if(target<0){
        target=xml.lastIndexOf("</p:presentation>");
        ext="<p:extLst>"+ext+"</p:extLst>";
      }
      if(target<0)throw new IOException("Missing section parent");
      xml=xml.substring(0,target)+ext+xml.substring(target);
      parse(xml);
    }
    return xml;
  }
  private static String rules(String source,String xml)throws Exception{
    if(!source.contains("o:hr=\"t\""))return xml;
    // Only match the simple VML horizontal rules that became zero-width shapes.
    Pattern rule=Pattern.compile("<w:pict(?: w14:anchorId=\"[0-9A-Fa-f]+\")?><v:rect id=\"_x0000_i[0-9]+\" style=\"width:0;height:1.5pt\" o:hralign=\"center\" o:hrstd=\"t\" o:hr=\"t\" fillcolor=\"#[a-fA-F0-9]{6}\" stroked=\"f\"/></w:pict>");
    Matcher m=rule.matcher(source);
    List<String> lines=new ArrayList<>();
    while(m.find())lines.add(m.group());
    if(lines.isEmpty())return xml;
    String begin="<mc:AlternateContent>",end="</mc:AlternateContent>";
    int cursor=0,used=0;
    StringBuilder result=new StringBuilder();
    for(int i=xml.indexOf(begin);i>=0;i=xml.indexOf(begin,cursor)){
      int j=xml.indexOf(end,i);
      if(j<0)throw new IOException("Incomplete shape");
      j+=end.length();
      String shape=xml.substring(i,j);
      result.append(xml,cursor,i);
      if(shape.contains("<wp:extent cx=\"0\" cy=\"19050\"/>")&&shape.contains("<wp:inline")&&
          shape.contains("width:0.00pt;height:1.50pt;")&&!shape.contains("<a:blip")&&!shape.contains("<w:t>")){
        if(used>=lines.size())return xml;
        result.append(lines.get(used++));
      }else result.append(shape);
      cursor=j;
    }
    if(used!=lines.size())return xml;
    return result.append(xml.substring(cursor)).toString();
  }
  static byte[] apply(byte[] original,byte[] exported,String type)throws Exception{
    if(type.equals("xlsx"))return exported;
    String main=type.equals("docx")?DOC:PPT;
    Map<String,String> old=parts(original,main), cur=parts(exported,main);
    Map<String,String> changes=new HashMap<>();
    String src=old.get(main), data=cur.get(main);
    String patched=main.equals(DOC)?rules(src,data):slides(src,data);
    if(!data.equals(patched))changes.put(main,patched);
    if(main.equals(PPT)&&cur.containsKey(NOTES)){
      String refs=cur.get(NOTES);
      if(refs.contains("../theme/theme2.xml")&&!cur.containsKey("ppt/theme/theme2.xml")){
        if(!cur.containsKey("ppt/theme/theme1.xml")||!old.getOrDefault(NOTES,"").contains("../theme/theme1.xml"))
          throw new IOException("Missing notes theme");
        changes.put(NOTES,refs.replace("../theme/theme2.xml","../theme/theme1.xml"));
      }
    }
    if(changes.isEmpty())return exported;
    ByteArrayOutputStream bytes=new ByteArrayOutputStream();
    try(ZipInputStream in=new ZipInputStream(new ByteArrayInputStream(exported));
        ZipOutputStream out=new ZipOutputStream(bytes)){
      for(ZipEntry e;(e=in.getNextEntry())!=null;){
        String name=e.getName();
        out.putNextEntry(new ZipEntry(name));
        if(changes.containsKey(name))out.write(changes.get(name).getBytes(StandardCharsets.UTF_8));
        else transfer(in,out);
        out.closeEntry();
      }
    }
    return bytes.toByteArray();
  }
}
