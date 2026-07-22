import Foundation
import Testing

@testable import IgirCore

@Suite("LogiqxDAT XML")
struct LogiqxDATXMLTests {
    private static var fixturesDats: URL {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures").appendingPathComponent("dats")
    }

    private static func fixtureContents(_ components: String...) throws -> String {
        var url = fixturesDats
        for component in components {
            url.appendPathComponent(component)
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test
    func parsesInlineLogiqxDat() throws {
        let xml = """
        <?xml version="1.0"?>
        <datafile>
          <header>
            <name>Nintendo - Nintendo Entertainment System</name>
            <description>example</description>
          </header>
          <game name="Advance Wars (USA)" id="1234">
            <description>Advance Wars (USA)</description>
            <category>Games</category>
            <rom name="Advance Wars (USA).nes" size="1" crc="00000001" md5="00000000000000000000000000000001" sha1="0000000000000000000000000000000000000001"/>
          </game>
          <game name="Advance Wars (USA) (Rev 1)" cloneof="Advance Wars (USA)" id="5678" cloneofid="1234">
            <description>Advance Wars (USA) (Rev 1)</description>
            <category>Games</category>
            <rom name="Advance Wars (USA) (Rev 1).nes" size="2" crc="00000002" md5="00000000000000000000000000000002" sha1="0000000000000000000000000000000000000002"/>
          </game>
        </datafile>
        """

        let props = try DATObject.fromXmlString(xml)
        #expect(props.datafile != nil)

        let dat = LogiqxDAT.fromObject(props.datafile!, props: DATProps(filePath: "/tmp/test.dat"))
        #expect(dat.getName() == "Nintendo - Nintendo Entertainment System")
        #expect(dat.getGames().count == 2)
        #expect(dat.getParents().count == 1)

        let parent = try #require(dat.getGames().first { $0.getName() == "Advance Wars (USA)" })
        #expect(parent.getRoms().count == 1)
        #expect(parent.getRoms()[0].getSize() == 1)
        #expect(parent.getRoms()[0].getCrc32() == "00000001")
        #expect(parent.getCategories() == ["Games"])

        let clone = try #require(dat.getGames().first { $0.getCloneOf() != nil })
        #expect(clone.getCloneOf() == "Advance Wars (USA)")
        #expect(clone.getCloneOfId() == "1234")
    }

    @Test
    func parsesOneDatFixture() throws {
        let xml = try Self.fixtureContents("one.dat")
        let props = try DATObject.fromXmlString(xml)
        let dat = LogiqxDAT.fromObject(props.datafile!, props: DATProps(filePath: "one.dat"))

        #expect(dat.getHeader().getName() == "One")
        #expect(dat.getGames().count >= 14)

        let foobar = try #require(dat.getGames().first { $0.getName() == "Foobar" })
        #expect(foobar.getRoms().count == 1)
        #expect(foobar.getRoms()[0].getName() == "Foobar.lnx")
        #expect(foobar.getRoms()[0].getSize() == 7)
        #expect(foobar.getRoms()[0].getCrc32() == "b22c9747")
        #expect(foobar.getRoms()[0].getStatus() == nil) // status="verified" dropped

        let fizzbuzz = try #require(dat.getGames().first { $0.getName() == "Fizzbuzz" })
        #expect(fizzbuzz.getCloneOf() == "Foobar")

        let threeFourFive = try #require(dat.getGames().first { $0.getName() == "Three Four Five" })
        #expect(threeFourFive.getRoms().count == 3)
        #expect(threeFourFive.getDisks().count == 2)

        let device = try #require(dat.getGames().first { $0.getName() == "Device" })
        #expect(device.getIsDevice())
    }

    @Test
    func parsesTwoDatHeaderOnly() throws {
        let xml = try Self.fixtureContents("two.dat")
        let props = try DATObject.fromXmlString(xml)
        let dat = LogiqxDAT.fromObject(props.datafile!, props: DATProps(filePath: "two.dat"))

        #expect(dat.getHeader().getName() == "Two")
        #expect(dat.getGames().isEmpty)
        #expect(dat.getParents().isEmpty)
    }

    @Test
    func parsesSoftwareListsFixture() throws {
        let xml = try Self.fixtureContents("snes", "mame0263-getsoftlist-snes.dat")
        let props = try DATObject.fromXmlString(xml)
        #expect(props.softwarelists != nil)

        let dat = SoftwareListsDAT.fromObject(props.softwarelists!, props: DATProps(filePath: "lists.dat"))
        #expect(dat.getGames().count >= 1)
        #expect(!dat.getHeader().getName().isEmpty)
    }

    @Test
    func parsesSoftwareListFixture() throws {
        let xml = try Self.fixtureContents(
            "snes",
            "mame-hash-snes-ed45a4f2234147bde0d8ee960c118066330886b3.dat"
        )
        let props = try DATObject.fromXmlString(xml)
        #expect(props.softwarelist != nil)

        let dat = SoftwareListDAT.fromObject(props.softwarelist!, props: DATProps(filePath: "snes.dat"))
        #expect(!dat.getName().isEmpty)
        #expect(dat.getGames().count >= 1)

        let first = try #require(dat.getGames().first)
        #expect(!first.getRoms().isEmpty)
    }

    @Test
    func parsesMameRoot() throws {
        let xml = """
        <?xml version="1.0"?>
        <mame build="0.263">
          <machine name="puckman">
            <description>PuckMan</description>
            <rom name="puckman.6e" size="4096" crc="bbbbbbbb" sha1="1111111111111111111111111111111111111111"/>
          </machine>
        </mame>
        """
        let props = try DATObject.fromXmlString(xml)
        let dat = MameDAT.fromObject(props.mame!, props: DATProps(filePath: "mame.xml"))
        #expect(dat.getHeader().getName() == "0.263")
        #expect(dat.getGames().count == 1)
        #expect(dat.getGames()[0].getName() == "puckman")
        #expect(dat.getGames()[0].getRoms()[0].getSize() == 4096)
    }
}
