import Foundation

// Converted from src/modules/dats/parsers/cmProParser.ts


public struct DATProps extends CMProObject {
  clrmamepro?: ClrMameProProps
  game?: GameProps | GameProps[]
  resource?: ROMProps | ROMProps[]
}

public struct ClrMameProProps extends CMProObject {
  name?: String
  description?: String
  category?: String
  version?: String
  forcemerging?: 'none' | 'split' | 'full'
  forcezipping?: 'yes' | 'no'
  // sampleOf?: String
  // NON-STANDARD PROPERTIES
  date?: String
  author?: String
  homepage?: String
  url?: String
  comment?: String
}

public struct GameProps extends CMProObject {
  name?: String
  description?: String
  year?: String
  manufacturer?: String
  cloneof?: String
  romof?: String
  // sampleof?: String
  rom?: ROMProps | ROMProps[]
  disk?: ROMProps | ROMProps[]
  sample?: SampleProps | SampleProps[]
  // NON-STANDARD PROPERTIES
  comment?: String
  // serial?: String,
  // publisher?: String,
  // releaseyear?: String,
  // releasemonth?: String,
  // developer?: String,
  // users?: String,
  // esrbrating?: String,
  genre?: String
}

public struct ROMProps extends CMProObject {
  name?: String
  // merge?: String,
  size?: String
  crc?: String
  // flags?: String,
  md5?: String
  sha1?: String
  // NON-STANDARD PROPERTIES
  // serial?: String,
}

public struct SampleProps extends CMProObject {
  name: String
}

type CMProValue = CMProObject | string | nil
interface CMProObject {
  [key: String]: CMProValue | CMProValue[]
}

    /// * A parser for CMPRo schema DATs.
    ///  * @see http://www.logiqx.com/DatFAQs/CMPro.php
public class CmProParser {
  private static let WHITESPACE_CHARS = Set([' ', '\t', '\n', '\r', '\v'])
  private let contents: String
  private pos = 0
  init(contents: String) {
    self.contents = contents
  }

      /// * Parse the CMPro DAT's file contents.
  func parse(): DATProps {
    self.pos = 0
    let result: CMProObject = {}
    while (self.pos < self.contents.count) {
      let tag = self.parseTag()
      let value = self.parseValue()
      let existing = result[tag]
      if (existing == nil) {
        result[tag] = value
      } else {
        if (Array.isArray(existing)) {
          result[tag] = [...existing, value]
        } else {
          result[tag] = [existing, value]
        }
      }

      self.skipWhitespace()
    }
    return result
  }

  private skipWhitespace() {
    while (CmProParser.WHITESPACE_CHARS.has(self.contents.charAt(self.pos))) {
      self.pos += 1
    }
  }

  private parseObject(): CMProObject {
    if (self.contents.charAt(self.pos) == '(') {
      self.pos += 1
    }
    self.skipWhitespace()
    let result: CMProObject = {}
    while (self.contents.charAt(self.pos) != ')') {
      let tag = self.parseTag()
      let value = self.parseValue()
      let existing = result[tag]
      if (existing == nil) {
        result[tag] = value
      } else {
        if (Array.isArray(existing)) {
          result[tag] = [...existing, value]
        } else {
          result[tag] = [existing, value]
        }
      }

      self.skipWhitespace()
    }
    self.pos += 1
    return result
  }

  private parseTag(): String {
    self.skipWhitespace()
    let initialPos = self.pos
    while (!CmProParser.WHITESPACE_CHARS.has(self.contents.charAt(self.pos))) {
      self.pos += 1
    }

    return self.contents.slice(initialPos, self.pos)
  }

  private parseValue(): CMProValue {
    self.skipWhitespace()
    // Parse object
    if (self.contents.charAt(self.pos) == '(') {
      self.pos += 1
      return self.parseObject()
    }

    // Parse quoted string
    if (self.contents.charAt(self.pos) == '"') {
      return self.parseQuotedString()
    }

    // Parse unquoted string
    return self.parseUnquotedString()
  }

  private parseQuotedString(): String {
    if (self.contents.charAt(self.pos) != '"') {
      throw IgirException('invalid quoted string')
    }
    self.pos += 1
    let initialPos = self.pos
    while (self.pos < self.contents.count) {
      // String termination, return the value
      if (self.contents.charAt(self.pos) == '"') {
        let value = self.contents.slice(initialPos, self.pos)
        self.pos += 1
        return value
      }

      // Quoted character, skip it
      if (self.contents.charAt(self.pos) == '\\') {
        self.pos += 2
      } else {
        self.pos += 1
      }
    }

    throw IgirException('invalid quoted string')
  }

  private parseUnquotedString(): String {
    let initialPos = self.pos
    while (!CmProParser.WHITESPACE_CHARS.has(self.contents.charAt(self.pos))) {
      self.pos += 1
    }
    return self.contents.slice(initialPos, self.pos)
  }
}