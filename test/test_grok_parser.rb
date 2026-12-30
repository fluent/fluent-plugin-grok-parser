require "helper"
require "tempfile"
require "fluent/plugin/parser_grok"

def str2time(str_time, format = nil)
  if format
    Time.strptime(str_time, format).to_i
  else
    Time.parse(str_time).to_i
  end
end

class GrokParserTest < ::Test::Unit::TestCase
  setup do
    Fluent::Test.setup
  end

  sub_test_case "timestamp" do
    test "timestamp iso8601" do
      internal_test_grok_pattern("%{TIMESTAMP_ISO8601:time}", "Some stuff at 2014-01-01T00:00:00+0900",
                                 event_time("2014-01-01T00:00:00+0900"), {})
    end

    test "datestamp rfc822 with zone" do
      internal_test_grok_pattern("%{DATESTAMP_RFC822:time}", "Some stuff at Mon Aug 15 2005 15:52:01 UTC",
                                 event_time("Mon Aug 15 2005 15:52:01 UTC"), {})
    end

    test "datestamp rfc822 with numeric zone" do
      internal_test_grok_pattern("%{DATESTAMP_RFC2822:time}", "Some stuff at Mon, 15 Aug 2005 15:52:01 +0000",
                                 event_time("Mon, 15 Aug 2005 15:52:01 +0000"), {})
    end

    test "syslogtimestamp" do
      internal_test_grok_pattern("%{SYSLOGTIMESTAMP:time}", "Some stuff at Aug 01 00:00:00",
                                 event_time("Aug 01 00:00:00"), {})
    end
  end

  test "date" do
    internal_test_grok_pattern("\\[(?<date>%{DATE} %{TIME} (?:AM|PM))\\]", "[2/16/2018 10:19:34 AM]",
                               nil, { "date" => "2/16/2018 10:19:34 AM" })
  end

  test "grok pattern not found" do
    assert_raise Fluent::Grok::GrokPatternNotFoundError do
      internal_test_grok_pattern("%{THIS_PATTERN_DOESNT_EXIST}", "Some stuff at somewhere", nil, {})
    end
  end

  test "multiple fields" do
    internal_test_grok_pattern("%{MAC:mac_address} %{IP:ip_address}", "this.wont.match DEAD.BEEF.1234 127.0.0.1", nil,
                               {"mac_address" => "DEAD.BEEF.1234", "ip_address" => "127.0.0.1"})
  end

  sub_test_case "complex pattern w/ grok_pattern_series" do
    test "legacy" do
      internal_test_grok_pattern("%{HTTPD_COMBINEDLOG}", '127.0.0.1 192.168.0.1 - [28/Feb/2013:12:00:00 +0900] "GET / HTTP/1.1" 200 777 "-" "Opera/12.0"',
                                  str2time("28/Feb/2013:12:00:00 +0900", "%d/%b/%Y:%H:%M:%S %z"),
                                  {
                                    "clientip"    => "127.0.0.1",
                                    "ident"       => "192.168.0.1",
                                    "auth"        => "-",
                                    "verb"        => "GET",
                                    "request"     => "/",
                                    "httpversion" => "1.1",
                                    "response"    => "200",
                                    "bytes"       => "777",
                                    "referrer"    => "\"-\"",
                                    "agent"       => "\"Opera/12.0\""
                                  },
                                  "time_key" => "timestamp",
                                  "time_format" => "%d/%b/%Y:%H:%M:%S %z",
                                  "grok_pattern_series" => "legacy"
                                )
    end

    test "ecs-v1" do
      internal_test_grok_pattern("%{HTTPD_COMBINEDLOG}", '127.0.0.1 192.168.0.1 - [28/Feb/2013:12:00:00 +0900] "GET / HTTP/1.1" 200 777 "-" "Opera/12.0"',
                                  str2time("28/Feb/2013:12:00:00 +0900", "%d/%b/%Y:%H:%M:%S %z"),
                                  {
                                    "apache.access.user.identity" => "192.168.0.1",
                                    "http.request.method"         => "GET",
                                    "http.response.body.bytes"    => 777,
                                    "http.response.status_code"   => 200,
                                    "http.version"                => "1.1",
                                    "source.address"              => "127.0.0.1",
                                    "url.original"                => "/",
                                    "user_agent.original"         => "Opera/12.0",
                                  },
                                  "time_key" => "timestamp",
                                  "time_format" => "%d/%b/%Y:%H:%M:%S %z",
                                  "grok_pattern_series" => "ecs-v1"
                                )
    end
  end

  test "custom pattern" do
    internal_test_grok_pattern("%{MY_AWESOME_PATTERN:message}", "this is awesome",
                               nil, {"message" => "this is awesome"},
                               "custom_pattern_path" => fixtures("my_pattern").to_s)
  end

  sub_test_case "OptionalType" do
    test "simple" do
      internal_test_grok_pattern("%{INT:user_id:integer} paid %{NUMBER:paid_amount:float}",
                                 "12345 paid 6789.10", nil,
                                 {"user_id" => 12345, "paid_amount" => 6789.1 })
    end

    test "array" do
      internal_test_grok_pattern("%{GREEDYDATA:message:array}",
                                 "a,b,c,d", nil,
                                 {"message" => %w(a b c d)})
    end

    test "array with delimiter" do
      internal_test_grok_pattern("%{GREEDYDATA:message:array:|}",
                                 "a|b|c|d", nil,
                                 {"message" => %w(a b c d)})
    end

    test "timestamp iso8601" do
      internal_test_grok_pattern("%{TIMESTAMP_ISO8601:stamp:time}", "Some stuff at 2014-01-01T00:00:00+0900",
                                 nil, {"stamp" => event_time("2014-01-01T00:00:00+0900")})
    end

    test "datestamp rfc822 with zone" do
      internal_test_grok_pattern("%{DATESTAMP_RFC822:stamp:time}", "Some stuff at Mon Aug 15 2005 15:52:01 UTC",
                                 nil, {"stamp" => event_time("Mon Aug 15 2005 15:52:01 UTC")})
    end

    test "datestamp rfc822 with numeric zone" do
      internal_test_grok_pattern("%{DATESTAMP_RFC2822:stamp:time}", "Some stuff at Mon, 15 Aug 2005 15:52:01 +0000",
                                 nil, {"stamp" => event_time("Mon, 15 Aug 2005 15:52:01 +0000")})
    end

    test "syslogtimestamp" do
      internal_test_grok_pattern("%{SYSLOGTIMESTAMP:stamp:time}", "Some stuff at Aug 01 00:00:00",
                                 nil, {"stamp" => event_time("Aug 01 00:00:00")})
    end

    test "timestamp with format" do
      internal_test_grok_pattern("%{TIMESTAMP_ISO8601:stamp:time:%Y-%m-%d %H%M}", "Some stuff at 2014-01-01 1000",
                                 nil, {"stamp" => event_time("2014-01-01 10:00")})
    end
  end

  sub_test_case "NoGrokPatternMatched" do
    test "with grok_failure_key" do
      config = %[
        grok_failure_key grok_failure
        <grok>
          pattern %{PATH:path}
        </grok>
      ]
      expected = {
        "grok_failure" => "No grok pattern matched",
        "message" => "no such pattern"
      }
      d = create_driver(config)
      d.instance.parse("no such pattern") do |_time, record|
        assert_equal(expected, record)
      end
    end

    test "without grok_failure_key" do
      config = %[
        <grok>
          pattern %{PATH:path}
        </grok>
      ]
      expected = {
        "message" => "no such pattern"
      }
      d = create_driver(config)
      d.instance.parse("no such pattern") do |_time, record|
        assert_equal(expected, record)
      end
    end
  end

  class EstimateCurrentEventFalseGrokParser < Fluent::Plugin::GrokParser
    config_set_default :estimate_current_event, false
  end

  sub_test_case "estimate_current_event" do
    test "false keeps the matched record instead of falling back" do
      config = %[
        estimate_current_event false
        grok_failure_key grok_failure
        grok_pattern %{IP:ip_address}
      ]
      d = create_driver(config)
      parsed = []
      d.instance.parse("127.0.0.1") do |time, record|
        parsed << [time, record]
      end
      assert_equal([[nil, {"ip_address" => "127.0.0.1"}]], parsed)
    end

    test "false leaves the time of an unmatched line nil" do
      config = %[
        estimate_current_event false
        grok_failure_key grok_failure
        grok_pattern %{IP:ip_address}
      ]
      d = create_driver(config)
      parsed = []
      d.instance.parse("not-an-ip") do |time, record|
        parsed << [time, record]
      end
      assert_equal([[nil, {"message" => "not-an-ip", "grok_failure" => "No grok pattern matched"}]], parsed)
    end

    test "false from config default leaves the time of a matched line nil" do
      config = %[
        grok_pattern %{IP:ip_address}
      ]
      d = Fluent::Test::Driver::Parser.new(EstimateCurrentEventFalseGrokParser).configure(config)
      parsed = []
      d.instance.parse("127.0.0.1") do |time, record|
        parsed << [time, record]
      end
      assert_equal([[nil, {"ip_address" => "127.0.0.1"}]], parsed)
    end

    test "false leaves the time of a matched line nil with grok section" do
      config = %[
        estimate_current_event false
        <grok>
          pattern %{IP:ip_address}
        </grok>
      ]
      d = create_driver(config)
      parsed = []
      d.instance.parse("127.0.0.1") do |time, record|
        parsed << [time, record]
      end
      assert_equal([[nil, {"ip_address" => "127.0.0.1"}]], parsed)
    end

    test "false leaves the time of an unmatched line nil with grok section" do
      config = %[
        estimate_current_event false
        grok_failure_key grok_failure
        <grok>
          pattern %{IP:ip_address}
        </grok>
      ]
      d = create_driver(config)
      parsed = []
      d.instance.parse("not-an-ip") do |time, record|
        parsed << [time, record]
      end
      assert_equal([[nil, {"message" => "not-an-ip", "grok_failure" => "No grok pattern matched"}]], parsed)
    end
  end

  sub_test_case "configure" do
    test "no grok patterns" do
      assert_raise Fluent::ConfigError do
        create_driver('')
      end
    end

    test "invalid config value type" do
      assert_raise Fluent::ConfigError do
        create_driver(%[
          <grok>
            pattern %{PATH:path:foo}
          </grok>
        ])
      end
    end

    test "invalid config value type and normal grok pattern" do
      d = create_driver(%[
        <grok>
          pattern %{PATH:path:foo}
        </grok>
        <grok>
          pattern %{IP:ip_address}
        </grok>
      ])
      assert_equal(1, d.instance.instance_variable_get(:@grok).parsers.size)
      logs = $log.instance_variable_get(:@logger).instance_variable_get(:@logdev).logs
      error_logs = logs.grep(/error_class/)
      assert_equal(1, error_logs.size)
      error_message = error_logs.first[/error="(.+)"/, 1]
      assert_equal("unknown value conversion for key:'path', type:'foo'", error_message)
    end

    test "keep original configuration" do
      config = %[
        <grok>
          pattern %{INT:user_id:integer} paid %{NUMBER:paid_amount:float}
        </grok>
      ]
      d = create_driver(config)
      assert_equal("%{INT:user_id:integer} paid %{NUMBER:paid_amount:float}", d.instance.config.elements("grok").first["pattern"])
    end
  end

  sub_test_case "grok_name_key" do
    test "one grok section with name" do
      d = create_driver(%[
        grok_name_key grok_name
        <grok>
          name path
          pattern %{PATH:path}
        </grok>
      ])
      expected = {
        "path" => "/",
        "grok_name" => "path"
      }
      d.instance.parse("/") do |time, record|
        assert_equal(expected, record)
      end
    end

    test "one grok section without name" do
      d = create_driver(%[
        grok_name_key grok_name
        <grok>
          pattern %{PATH:path}
        </grok>
      ])
      expected = {
        "path" => "/",
        "grok_name" => 0
      }
      d.instance.parse("/") do |time, record|
        assert_equal(expected, record)
      end
    end

    test "multiple grok sections with name" do
      d = create_driver(%[
        grok_name_key grok_name
        <grok>
          name path
          pattern %{PATH:path}
        </grok>
        <grok>
          name ip
          pattern %{IP:ip_address}
        </grok>
      ])
      expected = [
        { "path" => "/", "grok_name" => "path" },
        { "ip_address" => "127.0.0.1", "grok_name" => "ip" },
      ]
      records = []
      d.instance.parse("/") do |time, record|
        records << record
      end
      d.instance.parse("127.0.0.1") do |time, record|
        records << record
      end
      assert_equal(expected, records)
    end

    test "multiple grok sections without name" do
      d = create_driver(%[
        grok_name_key grok_name
        <grok>
          pattern %{PATH:path}
        </grok>
        <grok>
          pattern %{IP:ip_address}
        </grok>
      ])
      expected = [
        { "path" => "/", "grok_name" => 0 },
        { "ip_address" => "127.0.0.1", "grok_name" => 1 },
      ]
      records = []
      d.instance.parse("/") do |time, record|
        records << record
      end
      d.instance.parse("127.0.0.1") do |time, record|
        records << record
      end
      assert_equal(expected, records)
    end

    test "multiple grok sections with both name and index" do
      d = create_driver(%[
        grok_name_key grok_name
        <grok>
          name path
          pattern %{PATH:path}
        </grok>
        <grok>
          pattern %{IP:ip_address}
        </grok>
      ])
      expected = [
        { "path" => "/", "grok_name" => "path" },
        { "ip_address" => "127.0.0.1", "grok_name" => 1 },
      ]
      records = []
      d.instance.parse("/") do |time, record|
        records << record
      end
      d.instance.parse("127.0.0.1") do |time, record|
        records << record
      end
      assert_equal(expected, records)
    end
  end

  sub_test_case "keep_time_key" do
    test "true" do
      d = create_driver(%[
        keep_time_key true
        <grok>
          pattern "%{TIMESTAMP_ISO8601:time}"
        </grok>
      ])
      expected = [
        { "time" => "2014-01-01T00:00:00+0900" }
      ]
      records = []
      d.instance.parse("Some stuff at 2014-01-01T00:00:00+0900") do |time, record|
        assert_equal(event_time("2014-01-01T00:00:00+0900"), time)
        records << record
      end
      assert_equal(expected, records)
    end
  end

  sub_test_case "grok section" do
    sub_test_case "complex pattern w/ grok_pattern_series" do
      test "legacy" do
        d = create_driver(%[
          grok_pattern_series legacy
          <grok>
            pattern %{COMBINEDAPACHELOG}
            time_key timestamp
            time_format %d/%b/%Y:%H:%M:%S %z
          </grok>
        ])
        expected_record = {
          "clientip"    => "127.0.0.1",
          "ident"       => "192.168.0.1",
          "auth"        => "-",
          "verb"        => "GET",
          "request"     => "/",
          "httpversion" => "1.1",
          "response"    => "200",
          "bytes"       => "777",
          "referrer"    => "\"-\"",
          "agent"       => "\"Opera/12.0\""
        }
        d.instance.parse('127.0.0.1 192.168.0.1 - [28/Feb/2013:12:00:00 +0900] "GET / HTTP/1.1" 200 777 "-" "Opera/12.0"') do |time, record|
          assert_equal(expected_record, record)
          assert_equal(event_time("28/Feb/2013:12:00:00 +0900", format: "%d/%b/%Y:%H:%M:%S %z"), time)
        end
      end

      test "ecs-v1" do
        d = create_driver(%[
          grok_pattern_series ecs-v1
          <grok>
            pattern %{HTTPD_COMBINEDLOG}
            time_key timestamp
            time_format %d/%b/%Y:%H:%M:%S %z
          </grok>
        ])
        expected_record = {
          "apache.access.user.identity" => "192.168.0.1",
          "http.request.method"         => "GET",
          "http.response.body.bytes"    => 777,
          "http.response.status_code"   => 200,
          "http.version"                => "1.1",
          "source.address"              => "127.0.0.1",
          "url.original"                => "/",
          "user_agent.original"         => "Opera/12.0"
        }
        d.instance.parse('127.0.0.1 192.168.0.1 - [28/Feb/2013:12:00:00 +0900] "GET / HTTP/1.1" 200 777 "-" "Opera/12.0"') do |time, record|
          assert_equal(expected_record, record)
          assert_equal(event_time("28/Feb/2013:12:00:00 +0900", format: "%d/%b/%Y:%H:%M:%S %z"), time)
        end
      end
    end

    test "leading time type with following other type" do
      d = create_driver(%[
        <grok>
          pattern \\[%{HTTPDATE:log_timestamp:time:%d/%b/%Y:%H:%M:%S %z}\\] %{GREEDYDATA:message}
        </grok>
      ])
      expected_record = {
        "log_timestamp" => event_time("03/Feb/2019:06:47:21 +0530", format: "%d/%b/%Y:%H:%M:%S %z"),
        "message" => "Python-urllib/2.7"
      }
      d.instance.parse('[03/Feb/2019:06:47:21 +0530] Python-urllib/2.7') do |time, record|
        assert_equal(expected_record, record)
      end
    end

    test "timezone" do
      d = create_driver(%[
        <grok>
          pattern %{TIMESTAMP_ISO8601:time} %{GREEDYDATA:message}
          time_key time
          time_format %Y-%m-%d %H:%M:%S
          timezone Europe/Berlin
        </grok>
      ])
      d.instance.parse("2019-02-01 12:34:56 This is test") do |time, record|
        assert_equal(event_time("2019-02-01 12:34:56 +0100"), time)
        assert_equal({ "message" => "This is test" }, record)
      end
    end

    test "multiple timezone" do
      d = create_driver(%[
        <grok>
          pattern %{TIMESTAMP_ISO8601:time} 1 %{GREEDYDATA:message}
          time_key time
          time_format %Y-%m-%d %H:%M:%S
          timezone Europe/Berlin
        </grok>
        <grok>
          pattern %{TIMESTAMP_ISO8601:time} 2 %{GREEDYDATA:message}
          time_key time
          time_format %Y-%m-%d %H:%M:%S
          timezone Asia/Aden
        </grok>
      ])
      d.instance.parse("2019-02-01 12:34:56 1 This is test") do |time, record|
        assert_equal(event_time("2019-02-01 12:34:56 +0100"), time)
        assert_equal({ "message" => "This is test" }, record)
      end
      d.instance.parse("2019-02-01 12:34:56 2 This is test") do |time, record|
        assert_equal(event_time("2019-02-01 12:34:56 +0300"), time)
        assert_equal({ "message" => "This is test" }, record)
      end
    end

    sub_test_case "time_key" do
      test "grok section wins over parse section" do
        d = create_driver(%[
          time_key time
          <grok>
            pattern %{TIMESTAMP_ISO8601:time} %{TIMESTAMP_ISO8601:logtime} %{GREEDYDATA:message}
            time_key logtime
          </grok>
        ])
        parsed = []
        d.instance.parse("2025-01-02T03:04:05Z 2026-01-02T03:04:05Z hello") do |time, record|
          parsed << [time, record]
        end
        assert_equal([[event_time("2026-01-02T03:04:05Z"), { "time" => "2025-01-02T03:04:05Z", "message" => "hello" }]], parsed)
      end

      test "parse section is used without time_key in grok section" do
        d = create_driver(%[
          time_key logtime
          <grok>
            pattern %{TIMESTAMP_ISO8601:logtime} %{GREEDYDATA:message}
          </grok>
        ])
        parsed = []
        d.instance.parse("2026-01-02T03:04:05Z hello") do |time, record|
          parsed << [time, record]
        end
        assert_equal([[event_time("2026-01-02T03:04:05Z"), { "message" => "hello" }]], parsed)
      end

      test "time_type of parse section is used with time_key of parse section" do
        d = create_driver(%[
          time_key logtime
          time_type unixtime
          <grok>
            pattern %{NUMBER:logtime} %{GREEDYDATA:message}
          </grok>
        ])
        parsed = []
        d.instance.parse("1767323045 hello") do |time, record|
          parsed << [time, record]
        end
        assert_equal([[event_time("2026-01-02T03:04:05Z"), { "message" => "hello" }]], parsed)
      end

      test "utc of parse section is used for the event time only" do
        with_timezone("Asia/Tokyo") do
          d = create_driver(%[
            time_key logtime
            time_format %Y-%m-%d %H:%M:%S
            utc true
            <grok>
              pattern %{TIMESTAMP_ISO8601:logtime} %{TIMESTAMP_ISO8601:other:time}
            </grok>
          ])
          parsed = []
          d.instance.parse("2026-01-02 03:04:05 2026-01-02T03:04:06Z") do |time, record|
            parsed << [time, record]
          end
          assert_equal([[event_time("2026-01-02T03:04:05Z"), { "other" => event_time("2026-01-02T03:04:06Z") }]], parsed)
        end
      end

      test "time_type of parse section is not used with time_key of grok section" do
        d = create_driver(%[
          time_key epoch
          time_type unixtime
          <grok>
            pattern %{TIMESTAMP_ISO8601:logtime} %{GREEDYDATA:message}
            time_key logtime
          </grok>
        ])
        parsed = []
        d.instance.parse("2026-01-02T03:04:05Z hello") do |time, record|
          parsed << [time, record]
        end
        assert_equal([[event_time("2026-01-02T03:04:05Z"), { "message" => "hello" }]], parsed)
      end

      class DefaultTimeKeyGrokParser < Fluent::Plugin::GrokParser
        config_set_default :time_key, "logtime"
      end

      test "default time_key of parent plugin is not used" do
        d = Fluent::Test::Driver::Parser.new(DefaultTimeKeyGrokParser).configure(%[
          <grok>
            pattern %{TIMESTAMP_ISO8601:time} %{GREEDYDATA:message}
          </grok>
        ])
        parsed = []
        d.instance.parse("2026-01-02T03:04:05Z hello") do |time, record|
          parsed << [time, record]
        end
        assert_equal([[event_time("2026-01-02T03:04:05Z"), { "message" => "hello" }]], parsed)
      end

      test "time is used without any time_key" do
        d = create_driver(%[
          <grok>
            pattern %{TIMESTAMP_ISO8601:time} %{GREEDYDATA:message}
          </grok>
        ])
        parsed = []
        d.instance.parse("2026-01-02T03:04:05Z hello") do |time, record|
          parsed << [time, record]
        end
        assert_equal([[event_time("2026-01-02T03:04:05Z"), { "message" => "hello" }]], parsed)
      end
    end
  end

  sub_test_case "non-ASCII binary text" do
    test "pattern with non-ASCII characters matches" do
      d = create_driver(%[
        <grok>
          pattern %{HTTPDATE:timestamp} %{GREEDYDATA:city}
        </grok>
      ])
      records = []
      d.instance.parse("22/Nov/2023:18:18:09 +0100 München".b) do |_time, record|
        records << record
      end
      expected = [{ "timestamp" => "22/Nov/2023:18:18:09 +0100", "city" => "München" }]
      assert_equal(expected, records)
    end

    test "falls through to the next grok section" do
      d = create_driver(%[
        grok_name_key grok_name
        <grok>
          pattern %{HTTPDATE:timestamp} %{NUMBER:response}
        </grok>
        <grok>
          pattern %{TIMESTAMP_ISO8601:timestamp} %{GREEDYDATA:message}
        </grok>
      ])
      records = []
      d.instance.parse("2023-11-22 18:18:09.823+0100 Testing München".b) do |_time, record|
        records << record
      end
      expected = [{
        "timestamp" => "2023-11-22 18:18:09.823+0100",
        "message" => "Testing München".b,
        "grok_name" => 1
      }]
      assert_equal(expected, records)
    end

    test "invalid UTF-8 text falls back to grok_failure_key" do
      d = create_driver(%[
        grok_failure_key grok_failure
        <grok>
          pattern %{HTTPDATE:timestamp} %{GREEDYDATA:city}
        </grok>
      ])
      records = []
      d.instance.parse("22/Nov/2023:18:18:09 +0100 M\xFCnchen".b) do |_time, record|
        records << record
      end
      expected = [{
        "message" => "22/Nov/2023:18:18:09 +0100 M\xFCnchen".b,
        "grok_failure" => "No grok pattern matched"
      }]
      assert_equal(expected, records)
    end

    test "text in another encoding is not retried as UTF-8" do
      d = create_driver(%[
        <grok>
          pattern %{HTTPDATE:timestamp} %{GREEDYDATA:city}
        </grok>
      ])
      text = "22/Nov/2023:18:18:09 +0100 MÃ¼nchen".encode("ISO-8859-1")
      assert_raise(Encoding::CompatibilityError) do
        d.instance.parse(text) {}
      end
    end

    test "an error on the UTF-8 retry is raised" do
      d = create_driver({
        "grok_pattern" => "%{HTTPDATE:timestamp} %{GREEDYDATA:message}",
        "null_value_pattern" => "なし".b
      })
      assert_raise(Encoding::CompatibilityError) do
        d.instance.parse("22/Nov/2023:18:18:09 +0100 München".b) {}
      end
    end
  end

  private

  def create_driver(conf)
    Fluent::Test::Driver::Parser.new(Fluent::Plugin::GrokParser).configure(conf)
  end

  def internal_test_grok_pattern(grok_pattern, text, expected_time, expected_record, options = {})
    d = create_driver({"grok_pattern" => grok_pattern}.merge(options))

    # for the new API
    d.instance.parse(text) {|time, record|
      assert_equal(expected_time, time) if expected_time
      assert_equal(expected_record, record)
    }
  end
end
