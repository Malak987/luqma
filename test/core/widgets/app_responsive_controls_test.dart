import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/core/theme/app_sizes.dart';
import 'package:luqma_app/core/theme/app_theme.dart';
import 'package:luqma_app/core/widgets/app_button.dart';
import 'package:luqma_app/core/widgets/app_content_width.dart';
import 'package:luqma_app/core/widgets/app_text_field.dart';

void main() {
  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final size in [const Size(320, 568), const Size(820, 380)]) {
      testWidgets('shared controls remain usable at 2x text, $locale $size',
          (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const content = Key('form_content');
        const field = Key('form_field');
        const submit = Key('form_submit');
        final arabic = locale.languageCode == 'ar';
        final error = arabic
            ? 'راجع بيانات الحقل وأدخل قيمة صحيحة قبل تأكيد الطلب'
            : 'Check the details and enter a valid value before confirming';
        var taps = 0;

        await tester.pumpWidget(MaterialApp(
          locale: locale,
          theme: arabic ? AppTheme.dark : AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: AppContentWidth(
              key: content,
              maxWidth: AppSizes.formContentMaxWidth,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTextField(
                      key: field,
                      hintText: arabic ? 'العنوان' : 'Address',
                      height: 48,
                      errorText: error,
                      prefixIcon: const Icon(Icons.place_outlined),
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      key: submit,
                      text: arabic
                          ? 'تأكيد ومراجعة تفاصيل العنوان وإرسال الطلب'
                          : 'Confirm the address details and send the order',
                      icon: const Icon(Icons.done),
                      onPressed: () => taps++,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text(error), findsOneWidget);
        expect(tester.getSize(find.byKey(field)).height, greaterThan(48));
        expect(tester.getSize(find.byKey(submit)).height, greaterThanOrEqualTo(48));
        final viewport = find.descendant(
          of: find.byKey(content), matching: find.byType(SingleChildScrollView),
        );
        expect(tester.getSize(viewport).width,
            size.width < AppSizes.formContentMaxWidth ? size.width : AppSizes.formContentMaxWidth);
        await tester.ensureVisible(find.byKey(submit));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(submit).hitTestable());
        expect(taps, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
