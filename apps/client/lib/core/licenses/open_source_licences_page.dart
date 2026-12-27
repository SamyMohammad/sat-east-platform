import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class OpenSourceLicencesPage extends StatelessWidget {
  const OpenSourceLicencesPage({super.key});

  @override
  Widget build(BuildContext context) => Localizations.override(
    context: context,
    delegates: const [_LicencesDelegate()],
    child: const LicensePage(applicationName: 'Elmenshawy Math'),
  );
}

class _LicencesDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _LicencesDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en';

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(const _LicencesLocalizations());

  @override
  bool shouldReload(_LicencesDelegate old) => false;
}

class _LicencesLocalizations extends DefaultMaterialLocalizations {
  const _LicencesLocalizations();

  @override
  String get licensesPageTitle => 'Licences';

  @override
  String licensesPackageDetailText(int licenseCount) => switch (licenseCount) {
    0 => 'No licences.',
    1 => '1 licence.',
    _ => '$licenseCount licences.',
  };
}
