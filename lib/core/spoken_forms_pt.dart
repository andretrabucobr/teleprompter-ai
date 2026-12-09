import 'script_matcher.dart';

List<List<String>> spokenForms(ScriptWord word) {
  final forms = <List<String>>[[word.normalized]];
  final n = int.tryParse(word.normalized);
  if (n != null && n >= 0 && n <= 99) {
    final base = numberPt(n).split(' ');
    forms.add(base);
    if (n % 10 == 1 && (n == 1 || n >= 20)) forms.add([...base.take(base.length - 1), 'uma']);
    if (n % 10 == 2 && (n == 2 || n >= 20)) forms.add([...base.take(base.length - 1), 'duas']);
    if (n == 16) forms.add(['dezasseis']);
    if (n == 17) forms.add(['dezassete']);
    if (n == 14) forms.add(['catorze']);
  }
  const names = {'A':'a','B':'be','C':'ce','D':'de','E':'e','F':'efe','G':'ge','H':'aga','I':'i','J':'jota','K':'ca','L':'ele','M':'eme','N':'ene','O':'o','P':'pe','Q':'que','R':'erre','S':'esse','T':'te','U':'u','V':'ve','W':'dabliu','X':'xis','Y':'ipsilon','Z':'ze'};
  const acronyms = {'CPF','CNPJ','RG','CEP','INSS','SUS','MEI','NR','EPI','IA','TI','FGTS','PDF','CRM','CLT','ABNT','ASR','PCM','API','CPU','GPU','USB','APK'};
  final m = RegExp(r'^([A-Z]+)([0-9]*)$').firstMatch(word.text);
  if (m != null && acronyms.contains(m.group(1))) {
    final prefix = m.group(1)!;
    final suffix = m.group(2)!;
    final spelled = prefix.split('').map((c) => names[c]!).toList();
    if (suffix.isEmpty) {
      forms.add(spelled);
    } else {
      final value = int.tryParse(suffix);
      forms.add([prefix.toLowerCase(), suffix]);
      forms.add([...spelled, suffix]);
      if (value != null && value <= 99) {
        forms.add([prefix.toLowerCase(), ...numberPt(value).split(' ')]);
        forms.add([...spelled, ...numberPt(value).split(' ')]);
      }
    }
  }
  return forms;
}

String numberPt(int n) {
  const units = {0:'zero',1:'um',2:'dois',3:'tres',4:'quatro',5:'cinco',6:'seis',7:'sete',8:'oito',9:'nove',10:'dez',11:'onze',12:'doze',13:'treze',14:'quatorze',15:'quinze',16:'dezesseis',17:'dezessete',18:'dezoito',19:'dezenove'};
  const tens = {2:'vinte',3:'trinta',4:'quarenta',5:'cinquenta',6:'sessenta',7:'setenta',8:'oitenta',9:'noventa'};
  if (n < 20) return units[n]!;
  final tail = n % 10;
  return tail == 0 ? tens[n ~/ 10]! : [tens[n ~/ 10]!, 'e', units[tail]!].join(' ');
}

/// Ambiguous written/spoken variants observed in Brazilian Portuguese.
/// The tracker must require adjacent exact evidence; these are not free
/// replacements in the acoustic transcript or independent jump anchors.
List<List<String>> contextualSpokenForms(ScriptWord word) {
  switch (word.text) {
    case 'IA': return const [['e', 'a']];
    case 'ASR': return const [['a', 'sr'], ['a', 's', 'r']];
    case 'PCM': return const [['p', 'c', 'm'], ['pc', 'm']];
    case 'FlowText': return const [['flutext'], ['flutexto'], ['flow', 'text'], ['flu', 'text']];
    case 'iOS': return const [['i', 'os'], ['ai', 'os']];
    default: return const [];
  }
}
