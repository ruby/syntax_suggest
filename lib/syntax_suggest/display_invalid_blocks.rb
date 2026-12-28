# frozen_string_literal: true

require_relative "capture_code_context"
require_relative "display_code_with_line_numbers"

module SyntaxSuggest
  # Used for formatting invalid blocks
  class DisplayInvalidBlocks # :nodoc:
    attr_reader :filename

    def initialize(code_lines:, blocks:, io: $stderr, filename: nil, terminal: DEFAULT_VALUE, parse_errors: [])
      @io = io
      @blocks = Array(blocks)
      @filename = filename
      @code_lines = code_lines
      @unexpected_do_offsets = parse_errors.filter_map do |error|
        error.location.start_offset if conditional_predicate_error?(error) && error.location.slice == "do"
      end.to_set
      @document_missing_end = !@unexpected_do_offsets.empty? && parse_errors.any? { |error|
        error.message.start_with?("expected ") && error.message.include?("`end`")
      }

      @terminal = (terminal == DEFAULT_VALUE) ? io.isatty : terminal
    end

    def document_ok?
      @blocks.none? { |b| !b.hidden? }
    end

    def call
      if document_ok?
        return self
      end

      if filename
        @io.puts("--> #{filename}")
        @io.puts
      end
      @blocks.each do |block|
        display_block(block)
      end

      self
    end

    private def display_block(block)
      # Build explanation
      explain = ExplainSyntax.new(
        code_lines: block.lines
      ).call

      # Enhance code output
      # Also handles several ambiguious cases
      lines = CaptureCodeContext.new(
        blocks: block,
        code_lines: @code_lines
      ).call

      # Build code output
      document = DisplayCodeWithLineNumbers.new(
        lines: lines,
        terminal: @terminal,
        highlight_lines: block.lines
      ).call

      # Output syntax error explanation
      explanation_errors(explain, block).each do |e|
        @io.puts e
      end
      @io.puts

      # Output code
      @io.puts(document)
    end

    # A literal condition followed by an invalid do can look like a missing
    # end to the token counter. Prefer the parser's confirmed error at that
    # exact token in the original document, not a reparse of an isolated block.
    private def explanation_errors(explain, block)
      errors = explain.errors
      if !@unexpected_do_offsets.empty? && (missing_end_index = explain.missing.index("end"))
        unexpected_do = block.lines.any? do |line|
          line.tokens.any? do |token|
            token.type == :KEYWORD_DO && @unexpected_do_offsets.include?(token.location.start_offset)
          end
        end
        if unexpected_do
          errors[missing_end_index] = "Unexpected `do' in conditional predicate; expected `then', `;', or a newline."
          # A separate, real missing end can coexist with the invalid do.
          errors.insert(missing_end_index + 1, explain.why("end")) if @document_missing_end
        end
      end
      errors
    end

    private def conditional_predicate_error?(error)
      if error.respond_to?(:type)
        error.type == :conditional_predicate_term
      else
        # Prism 0.19 has no diagnostic type.
        error.message == "expected `then` or `;` or '\\n'"
      end
    end
  end
end
