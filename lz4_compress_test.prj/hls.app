<AutoPilot:project xmlns:AutoPilot="com.autoesl.autopilot.project" top="lz4CompressEngineRun" name="lz4_compress_test.prj" ideType="classic">
    <files>
        <file name="lz4_compress_test.cpp" sc="0" tb="false" cflags="-ID:/package/data_compression/L1/tests/lz4_compress/../../../L1/include/hw" csimflags="" blackbox="false"/>
        <file name="../../lz4_compress_test.cpp" sc="0" tb="1" cflags="-ID:/package/data_compression/L1/tests/lz4_compress/../../../L1/include/hw -Wno-unknown-pragmas" csimflags="" blackbox="false"/>
    </files>
    <solutions>
        <solution name="sol1" status=""/>
    </solutions>
    <Simulation argv="D:/package/data_compression/L1/tests/lz4_compress/../../../L1/tests/lz4_compress/sample.txt D:/package/data_compression/L1/tests/lz4_compress/../../../L1/tests/lz4_compress/sample.txt.encoded">
        <SimFlow name="csim" setup="false" optimizeCompile="false" clean="false" ldflags="" mflags=""/>
    </Simulation>
</AutoPilot:project>

