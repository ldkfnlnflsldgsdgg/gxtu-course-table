import 'package:flutter_test/flutter_test.dart';
import 'package:hsu_schedule/pixel_icons.dart';
import 'package:hsu_schedule/ui/components.dart';

void main() {
  test('course icons follow course names instead of the color slot', () {
    expect(courseIcon('大学英语1'), PixelIcons.translate_outlined);
    expect(courseIcon('大学日语1'), PixelIcons.translate_outlined);
    expect(courseIcon('大学英语1'), isNot(PixelIcons.sports_tennis_outlined));

    expect(courseIcon('体育1'), PixelIcons.sports_tennis_outlined);
    expect(courseIcon('高等数学A1'), PixelIcons.calculate_outlined);
    expect(courseIcon('线性代数'), PixelIcons.calculate_outlined);
    expect(courseIcon('C语言程序设计'), PixelIcons.code);
    expect(courseIcon('Python程序设计'), PixelIcons.code);
    expect(courseIcon('大学物理Ⅰ'), PixelIcons.science_outlined);
    expect(courseIcon('机械工程训练'), PixelIcons.factory_outlined);
    expect(courseIcon('工程图学'), PixelIcons.architecture_outlined);
    expect(courseIcon('计算机绘图训练'), PixelIcons.architecture_outlined);
    expect(courseIcon('工业设计概论'), PixelIcons.design_services_outlined);
    expect(courseIcon('二维软件辅助设计'), PixelIcons.design_services_outlined);
    expect(courseIcon('大学心理健康教育'), PixelIcons.favorite_border);
    expect(courseIcon('大学生安全教育'), PixelIcons.shield_outlined);
    expect(courseIcon('军事技能'), PixelIcons.flag_outlined);
    expect(courseIcon('现代物流管理'), PixelIcons.local_shipping_outlined);
    expect(courseIcon('经济学'), PixelIcons.bar_chart);
    expect(courseIcon('管理学'), PixelIcons.work_outline);
    expect(courseIcon('思想道德与法治'), PixelIcons.balance_outlined);
    expect(courseIcon('中国近现代史纲要'), PixelIcons.menu_book_outlined);
    expect(courseIcon('大数据管理与应用概论'), PixelIcons.bar_chart);
  });
}
