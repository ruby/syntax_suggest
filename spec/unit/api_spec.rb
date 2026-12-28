# frozen_string_literal: true

require_relative "../spec_helper"
begin
  require "ruby-prof"
rescue LoadError
end

module SyntaxSuggest
  RSpec.describe "Top level SyntaxSuggest api" do
    it "reports an unexpected do instead of a missing end for a literal condition" do
      source = <<~RUBY
        # café before the error
        describe "something" do
          if "does something" do
            print "foo"
          end
        end
      RUBY

      io = StringIO.new
      SyntaxSuggest.call(io: io, source: source)
      expect(io.string).to include("Unexpected `do' in conditional predicate")
      expect(io.string).not_to include("Unmatched keyword, missing `end' ?")
    end

    it "recognizes an unexpected do for unless and array predicates" do
      ["unless 1 do", "if [1] do", 'if "日本語" do'].each do |predicate|
        io = StringIO.new
        SyntaxSuggest.call(io: io, source: "#{predicate}\nend\n")
        expect(io.string).to include("Unexpected `do' in conditional predicate")
        expect(io.string).not_to include("Unmatched keyword, missing `end' ?")
      end
    end

    it "keeps the missing-end hint for a legal block in a conditional predicate" do
      ["if predicate do\nend\n", "if predicate\n  method do\nend\n"].each do |source|
        io = StringIO.new
        SyntaxSuggest.call(io: io, source: source)
        expect(io.string).to include("Unmatched keyword, missing `end' ?")
        expect(io.string).not_to include("Unexpected `do' in conditional predicate")
      end
    end

    it "preserves a real missing end alongside the unexpected do" do
      source = <<~RUBY
        def example
          if 1 do
          end
      RUBY
      io = StringIO.new
      SyntaxSuggest.call(io: io, source: source)
      expect(io.string).to include("Unexpected `do' in conditional predicate")
      expect(io.string).to include("Unmatched keyword, missing `end' ?")
    end

    it "preserves a missing parenthesis alongside the unexpected do" do
      io = StringIO.new
      SyntaxSuggest.call(io: io, source: "if 1 do\n  method(\nend\n")
      expect(io.string).to include("Unexpected `do' in conditional predicate")
      expect(io.string).to include("Unmatched `(', missing `)' ?")
      expect(io.string).not_to include("Unmatched keyword, missing `end' ?")
    end

    it "does not report do in a string on another missing-end block" do
      io = StringIO.new
      SyntaxSuggest.call(io: io, source: "def example\n  puts 'if 1 do'\n")
      expect(io.string).to include("Unmatched keyword, missing `end' ?")
      expect(io.string).not_to include("Unexpected `do' in conditional predicate")
    end

    it "has a `handle_error` interface" do
      fake_error = Object.new
      def fake_error.message
        "#{__FILE__}:216: unterminated string meets end of file "
      end

      def fake_error.is_a?(v)
        true
      end

      io = StringIO.new
      SyntaxSuggest.handle_error(
        fake_error,
        re_raise: false,
        io: io
      )

      expect(io.string.strip).to eq("")
    end

    it "raises original error with warning if a non-syntax error is passed" do
      error = NameError.new("blerg")
      io = StringIO.new
      expect {
        SyntaxSuggest.handle_error(
          error,
          re_raise: false,
          io: io
        )
      }.to raise_error { |e|
        expect(io.string).to include("Must pass a SyntaxError")
        expect(e).to eq(error)
      }
    end

    it "raises original error with warning if file is not found" do
      fake_error = SyntaxError.new
      def fake_error.message
        "#does/not/exist/lol/doesnotexist:216: unterminated string meets end of file "
      end

      io = StringIO.new
      expect {
        SyntaxSuggest.handle_error(
          fake_error,
          re_raise: false,
          io: io
        )
      }.to raise_error { |e|
        expect(io.string).to include("Could not find filename")
        expect(e).to eq(fake_error)
      }
    end

    it "respects highlight API" do
      core_ext_file = lib_dir.join("syntax_suggest").join("core_ext.rb")
      require_relative core_ext_file

      error_klass = Class.new do
        def path
          fixtures_dir.join("this_project_extra_def.rb.txt")
        end

        def detailed_message(**kwargs)
          "error"
        end
      end
      error_klass.prepend(SyntaxSuggest.module_for_detailed_message)
      error = error_klass.new

      expect(error.detailed_message(highlight: true)).to include(SyntaxSuggest::DisplayCodeWithLineNumbers::TERMINAL_HIGHLIGHT)
      expect(error.detailed_message(highlight: false)).to_not include(SyntaxSuggest::DisplayCodeWithLineNumbers::TERMINAL_HIGHLIGHT)
    end

    it "can be disabled via falsey kwarg" do
      core_ext_file = lib_dir.join("syntax_suggest").join("core_ext.rb")
      require_relative core_ext_file

      error_klass = Class.new do
        def path
          fixtures_dir.join("this_project_extra_def.rb.txt")
        end

        def detailed_message(**kwargs)
          "error"
        end
      end
      error_klass.prepend(SyntaxSuggest.module_for_detailed_message)
      error = error_klass.new

      expect(error.detailed_message(syntax_suggest: true)).to_not eq(error.detailed_message(syntax_suggest: false))
    end
  end
end
