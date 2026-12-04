import 'dart:convert';
import 'package:flutter/material.dart';

typedef FlowRequest = Future<Map<String, dynamic>> Function(String operation, Map<String, dynamic>? data);
const _pretty = JsonEncoder.withIndent('  ');

class NativeFlowEditor extends StatefulWidget {
  final FlowRequest request;
  final Future<void> Function(Uri) openPreview;
  const NativeFlowEditor({super.key, required this.request, required this.openPreview});
  @override State<NativeFlowEditor> createState() => _NativeFlowEditorState();
}

class _NativeFlowEditorState extends State<NativeFlowEditor> {
  Map<String,dynamic> meta = {}, doc = {};
  Map<String,dynamic> mapping = {};
  int selected = 0, revision = 0;
  bool busy = true, changed = false;
  String message = '';
  List<dynamic> get screens => doc['screens'] as List<dynamic>? ?? [];
  bool get editable => meta['editable'] == true;
  @override void initState() { super.initState(); load(); }
  Future<void> load({String? notice}) async {
    if (mounted) setState(() { busy = true; });
    try {
      final r = await widget.request('load', null);
      final decoded = jsonDecode(r['flow_json'] as String);
      if (decoded is! Map<String,dynamic> || decoded['screens'] is! List) throw const FormatException('No editable Flow JSON.');
      if (!mounted) return;
      setState(() { meta=r; doc=decoded; mapping=r['mapping'] is Map ? Map<String,dynamic>.from(r['mapping'] as Map) : {}; selected=0; revision++; changed=false; message=notice??''; });
    } catch(e) { if(mounted) setState(()=>message=e.toString()); }
    finally { if(mounted) setState(()=>busy=false); }
  }
  void mutate(VoidCallback update) { if(!editable||busy) return; setState(() { update(); changed=true; revision++; }); }
  void updateField(Map<String,dynamic> row,String key,String text) { if(!editable||busy)return; setState((){row[key]=text; changed=true;}); }
  Future<void> send(String op) async {
    if(busy) return;
    if(op!='preview'&&!editable)return;
    if((op=='upload'||op=='publish')&&changed){setState(()=>message='Save changes before uploading or publishing.');return;}
    if(op=='publish') {
      final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Publish Flow?'),content:const Text('Meta publication is irreversible for this draft. Confirm only after checking the provider preview.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Publish'))]));
      if(ok!=true||!mounted)return;
    }
    setState(()=>busy=true);
    try {
      final data=op=='save'?<String,dynamic>{'flow_json':_pretty.convert(doc),'mapping':mapping,'expected_hash':meta['expected_hash'],'note':'Edited in native Flutter'}:op=='publish'?<String,dynamic>{'confirm':'1'}:<String,dynamic>{};
      final r=await widget.request(op,data);
      if(!mounted)return;
      if(op=='preview'){final uri=Uri.tryParse(r['open']?.toString()??'');if(uri==null||uri.scheme!='https')throw const FormatException('Preview URL unavailable.');await widget.openPreview(uri);setState(()=>message=r['message']?.toString()??'Preview opened.');}
      else { await load(notice:r['message']?.toString()??'Saved'); }
    }catch(e){if(mounted)setState(()=>message=e.toString());}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<bool> confirmRemove(String what) async => await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text('Remove $what?'),content:const Text('Other components may refer to this item. Check the validation results before uploading.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Remove'))]))??false;
  String nextScreenId(){for(final letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')){final id='SCREEN_$letter';if(!screens.any((e)=>e['id']==id))return id;}return 'SCREEN_NEW';}
  Map<String,dynamic> component(String type){
    final name='field_${DateTime.now().microsecondsSinceEpoch}';
    if(type.startsWith('Text')&&type!='TextInput'&&type!='TextArea')return {'type':type,'text':'New text'};
    if(type=='Form')return {'type':'Form','name':name,'children':<dynamic>[]};
    if(type=='Footer')return {'type':type,'label':'Done','on-click-action':{'name':'complete','payload':<String,dynamic>{}}};
    if(type=='EmbeddedLink')return {'type':type,'text':'Continue','on-click-action':{'name':'navigate','next':{'type':'screen','name':screens.first['id']},'payload':<String,dynamic>{}}};
    final c=<String,dynamic>{'type':type,'name':name,'label':'New field','required':false};
    if(type=='TextInput')c['input-type']='text';
    if(['Dropdown','RadioButtonsGroup','CheckboxGroup','ChipsSelector'].contains(type))c['data-source']=[{'id':'yes','title':'Yes'},{'id':'no','title':'No'}];
    return c;
  }
  static const types=['TextHeading','TextSubheading','TextBody','TextCaption','TextInput','TextArea','Dropdown','RadioButtonsGroup','CheckboxGroup','DatePicker','OptIn','Form','Footer','EmbeddedLink'];
  Future<void> addComponent(List<dynamic> list) async {
    final type=await showDialog<String>(context:context,builder:(c)=>SimpleDialog(title:const Text('Add component'),children:types.map((t)=>SimpleDialogOption(onPressed:()=>Navigator.pop(c,t),child:Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(t)))).toList()));
    if(type!=null&&mounted)mutate(()=>list.add(component(type)));
  }
  Future<void> jsonEdit(dynamic value,void Function(dynamic) commit,{bool whole=false}) async {
    final controller=TextEditingController(text:_pretty.convert(value));
    String? error;
    final result=await showDialog<dynamic>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setLocal)=>AlertDialog(title:Text(whole?'Advanced Flow JSON':'Component properties'),content:SizedBox(width:640,child:TextField(controller:controller,maxLines:18,minLines:8,readOnly:!editable,style:const TextStyle(fontFamily:'monospace',fontSize:13),decoration:InputDecoration(errorText:error),autocorrect:false,enableSuggestions:false)),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Close')),if(editable)FilledButton(onPressed:(){try{final parsed=jsonDecode(controller.text);if(parsed is! Map<String,dynamic>||(whole&&parsed['screens'] is! List))throw const FormatException('Expected a JSON object.');Navigator.pop(c,parsed);}catch(e){setLocal(()=>error='Invalid JSON object');}},child:const Text('Apply'))])));
    controller.dispose();
    if(result!=null&&mounted)mutate(()=>commit(result));
  }
  Widget field(Map<String,dynamic> row,String key,String label,{bool multi=false})=>Padding(padding:const EdgeInsets.only(bottom:8),child:TextFormField(key:ValueKey('$revision/$selected/${identityHashCode(row)}/$key'),initialValue:row[key] is String?row[key] as String:'',readOnly:!editable||busy,maxLines:multi?3:1,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),onChanged:(v)=>updateField(row,key,v)));
  Widget components(List<dynamic> list,{int depth=0}) {
    if(depth>10)return const Text('Nested component: use advanced JSON properties.');
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[for(var i=0;i<list.length;i++) if(list[i] is Map<String,dynamic>) componentCard(list,i,depth) else Text('Unsupported component value — use JSON properties.'),if(editable)OutlinedButton.icon(onPressed:busy?null:()=>addComponent(list),icon:const Icon(Icons.add),label:const Text('Add component'))]);
  }
  Widget componentCard(List<dynamic> list,int index,int depth){
    final c=list[index] as Map<String,dynamic>;
    final type=c['type']?.toString()??'Component';
    return Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[Text(type,style:const TextStyle(fontWeight:FontWeight.bold)),IconButton(tooltip:'Properties / JSON',onPressed:busy?null:()=>jsonEdit(c,(v)=>list[index]=v),icon:const Icon(Icons.settings_outlined)),if(editable)...[IconButton(tooltip:'Move up',onPressed:busy||index==0?null:()=>mutate(()=>list.insert(index-1,list.removeAt(index))),icon:const Icon(Icons.arrow_upward)),IconButton(tooltip:'Move down',onPressed:busy||index>=list.length-1?null:()=>mutate(()=>list.insert(index+1,list.removeAt(index))),icon:const Icon(Icons.arrow_downward)),IconButton(tooltip:'Remove component',onPressed:busy?null:()async{if(await confirmRemove(type)&&mounted)mutate(()=>list.removeAt(index));},icon:const Icon(Icons.delete_outline))]]),
      if(c['text'] is String)field(c,'text','Text',multi:true),if(c['label'] is String)field(c,'label','Label'),if(c['name'] is String)field(c,'name','Answer / component key'),
      if(c['required'] is bool)SwitchListTile(title:const Text('Required'),value:c['required']==true,onChanged:editable&&!busy?(v)=>mutate(()=>c['required']=v):null),
      if(c['children'] is List)components(c['children'] as List,depth:depth+1),
      if(c['on-click-action'] is Map)Text('Action: ${c['on-click-action']['name']??'Not set'}'),
    ])));}
  Widget mappingEditor(){
    final fields=meta['rsvp_fields'];if(fields is! Map)return const SizedBox.shrink();
    final names=<String>{};void walk(dynamic x){if(x is List){for(final y in x)walk(y);}else if(x is Map){if(x['name'] is String&&['TextInput','TextArea','Dropdown','RadioButtonsGroup','CheckboxGroup','ChipsSelector','DatePicker','CalendarPicker','TimePicker','OptIn','PhotoPicker','DocumentPicker'].contains(x['type']))names.add(x['name'] as String);for(final y in x.values)walk(y);}}
    walk(screens);names.addAll(mapping.keys);
    return ExpansionTile(title:const Text('RSVP answer mapping'),children:names.map((n)=>Padding(padding:const EdgeInsets.all(8),child:DropdownButtonFormField<String>(isExpanded:true,value:fields.containsKey(mapping[n])?mapping[n] as String:'',decoration:InputDecoration(labelText:n),items:[const DropdownMenuItem(value:'',child:Text('Not mapped')),for(final e in fields.entries)DropdownMenuItem(value:e.key.toString(),child:Text(e.value.toString()))],onChanged:editable&&!busy?(v)=>mutate((){if(v==null||v.isEmpty){mapping.remove(n);}else{mapping[n]=v;}}):null))).toList());
  }
  Widget screenEditor(){
    if(screens.isEmpty)return const Text('No screens. Add a screen or use Advanced JSON.');
    if(selected>=screens.length)selected=0;
    final raw=screens[selected];if(raw is! Map<String,dynamic>)return const Text('Unsupported screen. Use Advanced JSON.');
    final layout=raw['layout'];final children=layout is Map?layout['children']:null;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[field(raw,'id','Screen ID'),field(raw,'title','Screen title'),SwitchListTile(title:const Text('Terminal screen'),value:raw['terminal']==true,onChanged:editable&&!busy?(v)=>mutate(()=>raw['terminal']=v):null),OutlinedButton(onPressed:busy?null:()=>jsonEdit(raw,(v)=>screens[selected]=v),child:const Text('Screen properties / JSON')),if(children is List)components(children)else const Text('Layout is not supported in visual mode. Use Advanced JSON.')]);
  }
  @override Widget build(BuildContext context){
    return Scaffold(appBar:AppBar(title:Text(meta['name']?.toString()??'Native Flow editor'),actions:[IconButton(tooltip:'Reload saved Flow',onPressed:busy||changed?null:()=>load(),icon:const Icon(Icons.refresh))]),body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
      if(busy)const LinearProgressIndicator(),if(message.isNotEmpty)Card(child:Padding(padding:const EdgeInsets.all(12),child:SelectableText(message))),
      if(meta.isEmpty)...[if(!busy)FilledButton(onPressed:()=>load(),child:const Text('Retry'))]else ...[
        Text('${meta['status']} · ${changed?'Unsaved edits':'Saved'}'),
        Wrap(spacing:8,runSpacing:8,children:[if(editable)FilledButton(onPressed:busy?null:()=>send('save'),child:const Text('Save draft')),if(editable)OutlinedButton(onPressed:busy||changed?null:()=>send('upload'),child:const Text('Upload to Meta')),if(meta['can_publish']==true)OutlinedButton(onPressed:busy||changed?null:()=>send('publish'),child:const Text('Publish')),OutlinedButton(onPressed:busy||changed?null:()=>send('preview'),child:const Text('Meta preview')),OutlinedButton(onPressed:busy?null:()=>jsonEdit(doc,(v){doc=v as Map<String,dynamic>;selected=0;},whole:true),child:const Text('Advanced JSON'))]),
        const Divider(),const Text('Screens',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
        Wrap(spacing:6,children:[for(var i=0;i<screens.length;i++) ChoiceChip(label:Text(screens[i] is Map?(screens[i]['id']??'Screen ${i+1}').toString():'Screen ${i+1}'),selected:selected==i,onSelected:busy?null:(_)=>setState(()=>selected=i)),if(editable)ActionChip(label:const Text('+ Screen'),onPressed:busy?null:()=>mutate((){screens.add({'id':nextScreenId(),'title':'New screen','terminal':true,'success':true,'layout':{'type':'SingleColumnLayout','children':[component('TextHeading'),component('Footer')]}});selected=screens.length-1;}))]),
        if(editable&&screens.length>1)Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:busy?null:()async{if(await confirmRemove('screen')&&mounted)mutate((){screens.removeAt(selected);selected=0;});},icon:const Icon(Icons.delete_outline),label:const Text('Remove selected screen'))),
        screenEditor(),mappingEditor(),
        ExpansionTile(title:const Text('Validation messages'),children:[for(final issue in (meta['issues'] as List? ?? []))ListTile(dense:true,title:Text(issue is Map?(issue['message']??'').toString():issue.toString())),for(final issue in (meta['provider_errors'] as List? ?? []))ListTile(dense:true,title:Text(issue is Map?(issue['message']??'').toString():issue.toString()))]),
        ExpansionTile(title:const Text('Saved versions'),children:[for(final v in (meta['versions'] as List? ?? []))ListTile(dense:true,title:Text('Version ${v['version_no']}'),subtitle:Text('${v['note']??''} · ${v['created_at']??''}'))]),
        const Text('Advanced properties, conditional logic, media components and custom endpoints can be edited in JSON. Save and check validation before uploading. Meta determines final approval.'),
      ]
    ])));
  }
}
