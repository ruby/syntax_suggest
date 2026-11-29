require_relative "../spec_helper"

module SyntaxSuggest
  RSpec.describe "Core extension" do
    it "SyntaxError monkepatch ensures there is a newline to the end of the file" do
      Dir.mktmpdir do |dir|
        tmpdir = Pathname(dir)
        file = tmpdir.join("file.rb")
        file.write(<<~EOM.strip)
          print 'no newline
        EOM

        core_ext_file = lib_dir.join("syntax_suggest").join("core_ext")
        require_relative core_ext_file

        original_message = "blerg"
        error = SyntaxError.new(original_message)
        def error.set_tmp_path_for_testing=(path)
          @tmp_path_for_testing = path
        end
        error.set_tmp_path_for_testing = file
        def error.path
          @tmp_path_for_testing
        end

        detailed = error.detailed_message(highlight: false, syntax_suggest: true)
        expect(detailed).to include("'no newline\n#{original_message}")
        expect(detailed).to_not include("print 'no newline#{original_message}")
      end
    end

    it "does not copy invalid source bytes into the syntax error" do
      Dir.mktmpdir do |dir|
        file = Pathname(dir).join("utf16.rb")
        text = "# encoding: utf-16le\nputs 'hello'\n"
        file.binwrite("\xFF\xFE".b + text.bytes.zip([0] * text.bytesize).flatten.pack("C*"))

        require_relative lib_dir.join("syntax_suggest").join("core_ext")

        error = SyntaxError.new("invalid multibyte char")
        def error.path
          @path
        end
        error.instance_variable_set(:@path, file)

        original = Encoding.default_external
        begin
          Encoding.default_external = Encoding::US_ASCII
          detailed = error.detailed_message(highlight: false, syntax_suggest: true)
        ensure
          Encoding.default_external = original
        end

        expect(detailed).to be_valid_encoding
        expect(detailed.b).not_to include("\xFF".b)
        expect(detailed).to include("invalid multibyte char")
        expect(detailed).not_to include("-->")
      end
    end
  end
end
