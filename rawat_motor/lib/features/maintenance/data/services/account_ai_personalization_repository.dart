import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/ai_personalization.dart';

/// Penyimpanan preferensi per akun; akses baris juga dibatasi oleh RLS.
class AccountAiPersonalizationRepository {
  AccountAiPersonalizationRepository(this._client);

  final SupabaseClient _client;

  Future<AiPersonalization> load(String userId) async {
    final row = await _client
        .from('account_ai_preferences')
        .select('assistant_name, style, response_length')
        .eq('user_id', userId)
        .maybeSingle();
    return AiPersonalization.fromJson(row);
  }

  Future<void> save(String userId, AiPersonalization preferences) async {
    await _client.from('account_ai_preferences').upsert({
      'user_id': userId,
      ...preferences.toJson(),
    });
  }

  Future<void> reset(String userId) async {
    await _client.from('account_ai_preferences').delete().eq('user_id', userId);
  }
}
