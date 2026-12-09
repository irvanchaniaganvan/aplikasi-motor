/// Nama merek aplikasi dan asisten AI Rawatin.
abstract final class Brand {
  static const appName = 'Rawatin';
  static const assistantName = 'PitMate';
  static const assistantDescriptor = 'Asisten AI Rawatin';

  static const assistantGreeting =
      'Halo, aku $assistantName, asisten AI $appName. Tanya apa saja soal perawatan motormu.';
  static const assistantDisclaimer =
      '$assistantName adalah AI dan bisa keliru. Cocokkan dengan buku manual motor kamu.';
  static const assistantInputHint =
      'Tanya $assistantName seputar perawatan motor...';
  static const assistantAvatarLabel = '$assistantName, asisten AI $appName';
  static const assistantGuideAction = 'Tanya $assistantName';
  static const assistantConsentTitle = 'Tanya $assistantName';
  static const assistantConsentLead =
      'Pertanyaanmu akan dikirim ke layanan AI supaya $assistantName bisa menjawab.';
  static const assistantConsentPrivacy =
      'Hanya pertanyaan, model motor, dan spesifikasi oli terverifikasi yang dikirim. Nama, nomor plat, riwayat servis, dan data pribadi lain tidak dikirim.';
  static const assistantIdentityAnswer =
      'Aku $assistantName, asisten AI di $appName. Aku membantu menjawab soal perawatan motor berdasarkan panduan di aplikasi, dan aku bisa keliru.';
}
