/// 内容合规改写（展示层）——与网页端 `lib/content/compliance.ts` 同一张表。
///
/// 古籍与术数文本里有不少「血光 / 官非 / 夭折 / 大富大贵 / 必为」这类词，
/// 在今天的上架审核与内容规范里容易被当成疾病、法律、暴力或绝对化断言。
/// 这里统一做去恐吓化、去绝对化、去医疗化的中性改写：
/// **只改表述，不改原文数据，也不改页面结构。**
///
/// 规则按「长词优先」排列，顺序不能随意调整——先替换短词会把长词拆散。
library;

/// 一条改写规则：正则 + 替换文本。
class ComplianceRule {
  const ComplianceRule(this.pattern, this.replacement);

  final String pattern;
  final String replacement;

  RegExp get regExp => RegExp(pattern);
}

/// 改写表。与 TS 版逐条对应。
const List<ComplianceRule> kComplianceRules = [
  // 健康 / 法律 / 人身安全（长词优先）
  ComplianceRule('血光官非|官非血光', '健康与法律方面的提醒'),
  ComplianceRule('手术血光|血光之灾', '健康方面的提醒'),
  ComplianceRule('血光', '健康方面的提醒'),
  ComplianceRule('官非', '法律事务提醒'),
  ComplianceRule('牢狱', '法律风险'),
  ComplianceRule('夭折|短命|早夭', '人生节奏需留意'),
  ComplianceRule('克夫克子|克夫|克妻|克子', '相处磨合提示'),
  ComplianceRule('孤克', '独立与相处磨合'),
  ComplianceRule('贫贱', '资源起伏'),
  ComplianceRule('灾祸|劫难', '波折'),
  ComplianceRule('大凶', '需多留意'),
  ComplianceRule('凶兆|凶相|凶象|凶星', '需留意的信号'),
  ComplianceRule('疾病|病症|病痛|患病|生病', '健康状态'),
  ComplianceRule('癌症|肿瘤|癌', '健康问题'),
  ComplianceRule('死亡|猝死|生死', '生命课题'),
  ComplianceRule('手术', '医疗事项'),
  ComplianceRule('用药|吃药', '专业医疗建议'),
  ComplianceRule('气血', '身心状态'),

  // 情感 / 人际
  ComplianceRule('桃花欲望|次桃花', '人缘与表达'),
  ComplianceRule('桃花', '人缘'),
  ComplianceRule('淫', '情感失序'),
  ComplianceRule('色欲|情欲', '情感与社交'),
  ComplianceRule('欲望', '兴趣'),
  ComplianceRule('好色', '情感表达丰富'),
  ComplianceRule('感情纠纷', '感情沟通课题'),
  ComplianceRule('六亲缘薄', '重视个人空间'),
  ComplianceRule('孤独', '独立'),
  ComplianceRule('孤寡', '独处'),
  ComplianceRule('宜迟婚', '感情节奏宜稳'),

  // 术数术语去恐吓化（保留星名，只改描述性词）
  ComplianceRule('无煞冲破', '无压力星曜影响'),
  ComplianceRule('煞冲破', '压力星曜影响'),
  ComplianceRule('煞星', '压力星曜'),
  ComplianceRule('神煞', '传统星曜'),
  ComplianceRule('鬼神|神仙', '传统象征'),
  ComplianceRule('化气为肃杀', '化气为执行'),
  ComplianceRule('化气为囚', '化气为规范'),
  ComplianceRule('化气为暗', '化气为研究'),
  ComplianceRule('化气为桃花', '化气为人缘'),
  ComplianceRule('化气为耗', '化气为流动'),
  ComplianceRule('必为高官', '传统说法中有利于公职发展'),
  ComplianceRule('不凡之业', '较好的发展'),
  ComplianceRule('金属意外', '金属相关注意事项'),

  // 财富 / 地位 / 吉凶绝对化
  ComplianceRule('大富大贵', '资源与机会较充足'),
  ComplianceRule('大富', '资源较充足'),
  ComplianceRule('大贵', '社会评价较高'),
  ComplianceRule('富贵', '安稳丰足'),
  ComplianceRule('帝座|帝星', '核心主星'),
  ComplianceRule('吉星', '有利因素'),
  ComplianceRule('吉凶', '顺逆'),
  ComplianceRule('凶', '挑战'),
  ComplianceRule('煞', '压力'),
  ComplianceRule('孤君|孤峰', '独立'),
  ComplianceRule('必然', '通常'),
  ComplianceRule('必有', '常有'),
  ComplianceRule('必主', '多主'),
  ComplianceRule('必为', '多为'),
  ComplianceRule('必致', '可能导致'),
  ComplianceRule('必生', '容易产生'),
  ComplianceRule('必得', '容易得到'),

  // 绝对化 / 广告法风险
  ComplianceRule('必会|必定|必将|一定会|必然会', '可能'),
  ComplianceRule('正宗', '体系化'),
  ComplianceRule('绝对', '较为'),
  ComplianceRule('100%', '多数情况下'),
  ComplianceRule('保证', '尽量'),

  // 迷信 / 违规服务话术
  ComplianceRule('算命|占卜', '传统术数文化分析'),
  ComplianceRule('风水', '传统环境文化'),
  ComplianceRule('改运|转运', '状态调整'),
  ComplianceRule('消灾', '风险防范'),
  ComplianceRule('开光|符咒|法事', '传统文化符号'),
  ComplianceRule('因果报应', '行为与结果的关联'),
  ComplianceRule('前世|轮回', '传统叙事'),
];

/// 对任意展示文本做合规改写；幂等，可重复调用。
String sanitize(String? input) {
  if (input == null || input.isEmpty) return '';
  var text = input;
  for (final rule in kComplianceRules) {
    text = text.replaceAll(rule.regExp, rule.replacement);
  }
  return text;
}
