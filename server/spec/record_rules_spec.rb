# frozen_string_literal: true

require_relative "spec_helper"

# The checks that need nothing but the record itself.
class RecordRulesSpec < Minitest::Test
  include ChainHelpers

  def setup
    setup_chain
    @bob = declare("bob").digest
  end

  def note(**extra) = post("bob", @bob, ack: [@bob], **extra)

  # An identity declaration of Bob's, for the fields only one may hold.
  def redeclare(**extra) = note(type: "reputablechat:identity:#{version}", **extra)

  def test_a_well_formed_attestation_is_accepted
    accept(note(scores: rating("carol")))
  end

  # --- sections 1 and 2 -----------------------------------------------------

  def test_the_record_hash_is_sha256_over_payload_newline_signature
    record = note
    assert_equal Digest::SHA256.hexdigest("#{record.payload}\n#{record.signature}"), record.digest
  end

  def test_a_payload_that_is_not_canonical_is_refused
    canonical = note.payload
    {
      "whitespace" => canonical.sub(",", ", "),
      "unsorted keys" => canonical.sub('{"ack"', '{"zz":1,"ack"'),
      "a duplicate key" => canonical.sub("{", '{"body":"x",'),
      "an escaped character canonical form writes raw" => canonical.sub('"body":""') { "\"body\":\"\\u00e9\"" }
    }.each do |what, payload|
      refuse(sign_raw("bob", payload), /canonical|JSON/)
    rescue Minitest::Assertion => e
      raise e.exception("#{what}: #{e.message}")
    end
  end

  def test_a_floating_point_number_is_refused
    refuse(sign_raw("bob", note.payload.sub(/"ts":\d+/, '"ts":1.5')), /floating-point/)
  end

  def test_an_integer_javascript_cannot_represent_is_refused
    refuse(sign_raw("bob", note.payload.sub(/"ts":\d+/, '"ts":9007199254740993')), /JavaScript/)
  end

  def test_a_signature_by_neither_carried_key_is_refused
    forged = Agnostic::Record.new(payload: note.payload, signature: Agnostic::Keys.sign(key("mallory"), note.payload))
    refuse(forged, /verifies against no key/)
  end

  def test_a_padded_or_misspelled_key_is_refused
    refuse(note(pubkey: "#{pub('bob')}="), /signing key/)
  end

  def test_text_holds_no_control_characters_but_tab_newline_and_return
    accept(redeclare(body: "one\ttwo\nthree\r\nfour"))
    refuse(redeclare(body: "bell\u0007"), /body must be Text/)
  end

  def test_text_has_its_surrounding_whitespace_removed
    refuse(redeclare(body: " padded"), /body must be Text/)
    refuse(redeclare(body: "padded "), /body must be Text/)
  end

  # --- section 3, fields -----------------------------------------------

  def test_the_type_names_reputablechat_a_record_type_and_a_version
    refuse(note(type: "reputablechat:attestation"), /type must be/)
    refuse(note(type: "reputablechat:gossip:#{version}"), /type must be/)
    refuse(note(type: "otherchat:attestation:#{version}"), /type must be/)
  end

  def test_a_version_this_server_does_not_implement_is_refused
    refuse(note(type: "reputablechat:attestation:v0.002"), /not one this server implements/)
  end

  def test_every_record_but_a_first_declaration_carries_an_account_id
    record = sign("bob", { "ack" => [@bob], "type" => "reputablechat:attestation:#{version}", "scores" => {} })
    refuse(record, /id must be an account ID/)
  end

  def test_a_first_declaration_carries_pubkey
    record = sign("carol", { "ack" => [tim], "title" => "Carol", "type" => "reputablechat:identity:#{version}",
                             "mpubkey" => pub("carol") }, field: "mpubkey")
    refuse(record, /must carry pubkey/)
  end

  def test_ack_is_sorted_with_no_duplicates
    refuse(sign("bob", { "ack" => [@bob, tim].sort.reverse, "id" => @bob }), /sorted/)
    refuse(sign("bob", { "ack" => [@bob, @bob], "id" => @bob }), /sorted/)
  end

  def test_an_ordinary_record_acks_at_most_16
    many = Array.new(17) { |i| Digest::SHA256.hexdigest(i.to_s) }.sort
    refuse(post("bob", @bob, ack: many), /over the limit of 16/)
  end

  def test_only_the_genesis_has_an_empty_ack
    refuse(post("bob", @bob, ack: []), /empty ack/)
  end

  def test_body_is_required_and_at_most_16000_bytes
    refuse(sign_raw("bob", Agnostic::Canonical.dump(note.fields.except("body"))), /body/)
    accept(redeclare(body: "x" * 16_000))
    refuse(redeclare(body: "x" * 16_001), /body/)
  end

  def test_only_the_genesis_and_releases_carry_rules
    refuse(note(rules: "My own rules"), /only the genesis record and releases/)
  end

  # RULE (yours): the chain refuses anything the rules do not define, so
  # nobody can put content on every server through a spare field.
  def test_the_chain_refuses_what_the_rules_do_not_define
    %w[note title url file lang target kind].each { |field| refuse(note(field.to_sym => "x"), /carries #{field}, beyond/) }
    %w[kind scores target].each { |field| refuse(redeclare(field.to_sym => "x"), /carries #{field}, beyond/) }
    refuse(note(type: "reputablechat:attestation:#{version}:chat"), /nothing further/)
  end

  # RULE (yours): messages, and what people say about them, stay with the
  # server that serves them.
  def test_messages_and_reactions_are_not_records
    %w[message reaction].each do |kind|
      record = sign("bob", { "ack" => [@bob], "id" => @bob, "type" => "reputablechat:#{kind}:#{version}", "body" => "Hello." })
      refuse(record, /type must be/)
    end
  end

  def test_a_body_is_empty_where_the_rules_give_it_no_use
    refuse(note(body: "Hello."), /body of this record .* is empty/)
    %w[compromised quorum].each do |kind|
      refuse(notice(kind, body: "Hello.", target: [@bob]), /body of this record .* is empty/)
    end
  end

  # --- sections 4 to 7 --------------------------------------------------------

  def test_an_identity_declarations_fields_have_their_forms
    refuse(redeclare(title: ""), /handle/)
    refuse(redeclare(url: "https://example.com/a b"), /url/)
    refuse(redeclare(url: "x" * 2_049), /url/)
    refuse(redeclare(epubkey: "short"), /encryption key/)
    accept(redeclare(title: "T", url: "https://203.0.113.7:9393", epubkey: pub("bob-messages"), file: ["#{'a' * 64}.png"]))
  end

  def test_a_file_is_its_sha256_a_dot_and_a_text_name_of_at_most_255_bytes_in_all
    sha = "a" * 64
    ["png", "tar.gz", "README.md", "Garden plans (1).pdf", "a/b", "日本語.pdf", "x" * 190, "é" * 95].each do |name|
      accept(redeclare(file: ["#{sha}.#{name}"]))
    end
    [sha, "#{sha}.", "#{sha}.#{'x' * 191}", "#{sha}.#{'é' * 95}x", "#{'a' * 63}.png", "#{'A' * 64}.png", "#{sha}. png",
     "#{sha}.png ", "#{sha}.png\n", "#{sha}.a\u0007b", 7].each do |file|
      refuse(redeclare(file: [file]), /list of one file/)
    end
  end

  def test_an_avatar_is_one_file
    refuse(redeclare(file: []), /list of one file/)
    refuse(redeclare(file: ["#{'a' * 64}.png", "#{'b' * 64}.png"]), /list of one file/)
    refuse(redeclare(file: "#{'a' * 64}.png"), /list of one file/)
  end

  # The handle, like the bio, is optional; where there is one it is 1 to 64
  # bytes.
  def test_an_identity_declaration_may_have_a_handle_of_1_to_64_bytes
    refuse(declare_record("dave", title: "x" * 65), /handle/)
    accept(sign("dave", { "ack" => [tim], "type" => "reputablechat:identity:#{version}" }))
  end

  def test_adjudicators_are_at_most_16_account_ids
    refuse(declare_record("dave", adjudicators: Array.new(17) { |i| Digest::SHA256.hexdigest(i.to_s) }), /adjudicators/)
  end

  def test_an_attestation_rates_with_decimals_from_minus_one_to_one
    attest = ->(score) { post("bob", @bob, ack: [@bob], type: "reputablechat:attestation:#{version}", scores: { tim => score }) }
    accept(attest.({ "reputation" => "0.5", "trust" => "1" }))
    refuse(attest.({ "reputation" => "0.50", "trust" => "1" }), /scores entry/)
    refuse(attest.({ "reputation" => ".5", "trust" => "1" }), /scores entry/)
    refuse(attest.({ "reputation" => "-0", "trust" => "1" }), /scores entry/)
    refuse(attest.({ "reputation" => "1.5", "trust" => "1" }), /scores entry/)
    refuse(attest.({ "reputation" => "0.5" }), /scores entry/)
  end

  def test_an_attestation_requires_scores
    refuse(post("bob", @bob, ack: [@bob], type: "reputablechat:attestation:#{version}"), /requires scores/)
  end

  # RULE (yours): people without an account can be rated, under the SHA-256 of
  # their site and name. The rules' own example is held to its hash here.
  def test_an_outside_name_is_rated_under_the_hash_the_rules_give
    subject = Digest::SHA256.hexdigest("reddit.com:Example123")
    text = File.read(File.expand_path("../../docs/project/rules/#{version}.md", __dir__), encoding: "UTF-8")
    assert_includes text, "`reddit.com:Example123`, rated under `#{subject}`"
    accept(note(scores: { subject => { "reputation" => "0.2", "trust" => "0" } }))
    refuse(note(scores: { "reddit.com:Example123" => { "reputation" => "0.2", "trust" => "0" } }), /scores entry/)
  end

  def test_a_notice_is_of_one_of_the_four_kinds
    refuse(notice(nil), /requires kind/)
    refuse(notice("outage"), /requires kind/)
  end

  def test_a_quorum_and_a_compromised_notice_name_records_and_a_key_change_does_not
    %w[compromised quorum].each { |kind| refuse(notice(kind), /requires target/) }
    refuse(notice("key-change", body: pub("bob2"), target: [@bob]), /carries target/)
  end

  def test_a_key_change_body_is_the_new_key_and_nothing_else
    refuse(post("bob", @bob, ack: [@bob], type: "reputablechat:notice:#{version}", kind: "key-change",
                             body: "#{pub('bob2')} please"), /body is the new key/)
  end

  def test_a_heartbeat_carries_nothing_beyond_the_common_fields_and_endorse
    beat = ->(**extra) { post("bob", @bob, ack: [@bob], type: "reputablechat:heartbeat:#{version}", **extra) }
    refuse(beat.(title: "Beat"), /beyond what it may hold/)
    refuse(beat.(transfer: { "out" => [{ "to" => @bob, "value" => "1" }] }), /beyond what it may hold/)
    refuse(beat.(body: "thump"), /body of this record .* is empty/)
    accept(beat.(endorse: [@bob]))
  end

  def test_a_transfer_names_a_currency_exactly_when_it_spends
    refuse(note(transfer: { "in" => [@bob], "out" => [{ "to" => @bob, "value" => "1" }] }), /currency and in go together/)
    refuse(note(transfer: { "currency" => tim, "out" => [{ "to" => @bob, "value" => "1" }] }), /currency and in go together/)
    refuse(note(transfer: {}), /in, out or both/)
  end

  def test_outputs_are_positive_decimals_sorted_by_account
    out = ->(*entries) { declare_record("dave", transfer: { "out" => entries }) }
    refuse(out.({ "to" => tim, "value" => "0" }), /greater than zero/)
    refuse(out.({ "to" => tim, "value" => 1 }), /greater than zero/)
    refuse(out.(*[{ "to" => @bob, "value" => "1" }, { "to" => tim, "value" => "1" }].sort_by { |o| o["to"] }.reverse),
           /sorted by to/)
  end

  private

  def notice(kind, **extra)
    post("bob", @bob, ack: [@bob], type: "reputablechat:notice:#{version}", **{ kind: kind }.compact, **extra)
  end

  def declare_record(name, **extra)
    sign(name, { "ack" => [tim], "title" => name.capitalize, "type" => "reputablechat:identity:#{version}" }
                 .merge(extra.transform_keys(&:to_s)))
  end
end
