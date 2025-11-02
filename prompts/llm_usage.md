# 大模型辅助使用记录

## 基本信息

- **模型名称**：
  - **Cursor 系列**：Cursor Agent
  - **开源模型**：DeepSeek-V2
  - **国内商用**：通义千问3-Coder-Plus
- **提供方 / 访问方式**：
  - 阿里云百炼 (https://bailian.console.aliyun.com/)
  - Deepseek (https://www.deepseek.com/)
- **使用日期**：2025-11-1
- **项目名称**：LZ4 Compress L1 算子优化

---

## 使用场景 1

### 主要用途
<!-- 例如：代码重构 / 性能优化建议 / HLS pragma 指导 / 文档撰写 / 调试协助 等 -->
代码理解与重构
### 完整 Prompt 内容
```
下方的头文件是HLS中关于lz4_compress压缩算法的算子，请对代码进行解释并进行必要的注释,并说明其优化点
```

### 模型输出摘要
<!-- 简述模型给出的主要结论、建议或代码修改方案 -->
lz_compress：是LZ77压缩算法的HLS实现，用于在FPGA上进行硬件加速的数据压缩。
  主要组件包括：
  1.核心lz压缩模块与流式lz压缩模块 lzCompress
    使用滑动窗口和哈希字典进行字符匹配
  2.哈希字典设计
    typedef ap_uint<MATCH_LEVEL * c_dictEleWidth> uintDictV_t;
  3.字典查找与更新

lz4_compress：这是一个用于FPGA硬件加速的LZ4压缩算法的HLS实现。
  主要组件包括：
  1.核心压缩模块 lz4CompressPart1
  2.lz4编码模块 lz4CompressPart2
  3.lz4核心处理流水线 hlsLz4Core

可优化点（主要建议）：lz_compress中的循环逻辑优化，lz4中的part1数据流优化；lz4中的part2状态机优化；内存访问与流深度优化。
### 人工审核与采纳情况
<!-- 说明：
- 哪些建议被采纳并应用到代码中
- 哪些建议经过验证后未采纳（原因）
- 是否进行了二次验证或仿真测试
-->

由于在数字电路中对状态机与状态转移过程相对熟悉，且lz4_compress属于算子优化的核心实现头文件，所以计划从lz4CompressPart2的状态机化简着手，进行判断状态的合并与删减。

---

## 使用场景 2

### 主要用途
<!-- 如有多次使用，可复制上述模板继续填写 -->
性能优化建议；调试协助
### 完整 Prompt 内容
```
对lz4中的part2状态机优化，可以从化简状态机数量或使用独热码重写状态机入手
```

### 模型输出摘要
<!-- 主要结论 -->
要lz4中的part2状态机优化，可使用预读取来打破数据依赖。使用局部变量缓存以减少位选择操作延迟等，以下是优化后的代码：

```  
static void lz4CompressPart2(hls::stream<uint8_t>& in_lit_inStream,
                             hls::stream<ap_uint<64> >& in_lenOffset_Stream,
                             hls::stream<ap_uint<8> >& outStream,
                             hls::stream<bool>& endOfStream,
                             hls::stream<uint32_t>& compressdSizeStream,
                             uint32_t input_size) {
    // LZ4 Compress STATES
    enum lz4CompressStates { WRITE_TOKEN, WRITE_LIT_LEN, WRITE_MATCH_LEN, WRITE_LITERAL, WRITE_OFFSET0, WRITE_OFFSET1 };
    
    // 优化：使用寄存器变量减少访问延迟
    uint32_t lit_len = 0;
    uint16_t outCntr = 0;
    uint32_t compressedSize = 0;
    enum lz4CompressStates next_state = WRITE_TOKEN;
    uint16_t lit_length = 0;
    uint16_t match_length = 0;
    uint16_t write_lit_length = 0;
    ap_uint<16> match_offset = 0;
    bool lit_ending = false;
    bool extra_match_len = false;
    
    // 优化：添加预读取缓冲区和状态标志
    ap_uint<64> lenOffsetBuffer;
    bool hasBuffer = false;
    bool buffer_valid = false;
    
    // 优化：使用寄存器绑定
    #pragma HLS BIND_STORAGE variable=lit_length type=register
    #pragma HLS BIND_STORAGE variable=match_length type=register
    #pragma HLS BIND_STORAGE variable=write_lit_length type=register
    #pragma HLS BIND_STORAGE variable=match_offset type=register
    #pragma HLS BIND_STORAGE variable=lit_ending type=register
    #pragma HLS BIND_STORAGE variable=extra_match_len type=register
    
    // 优化：预计算变量
    ap_uint<16> match_offset_plus_one = 0;
    
    // 优化：提前读取第一个值
    if (!in_lenOffset_Stream.empty()) {
        lenOffsetBuffer = in_lenOffset_Stream.read();
        hasBuffer = true;
        buffer_valid = true;
    }

lz4_compress:
    for (uint32_t inIdx = 0; (inIdx < input_size) || hasBuffer;) {
        #pragma HLS PIPELINE II=1 style=flp
        #pragma HLS LATENCY min=0 max=2
        #pragma HLS LOOP_TRIPCOUNT min=1024 max=65536
        
        ap_uint<8> outValue = 0;
        bool write_output = false;
        bool read_next_offset = false;

        // 优化：使用本地变量缓存，减少位选择操作延迟
        ap_uint<32> lit_len_tmp;
        ap_uint<16> match_len_tmp;
        ap_uint<16> match_off_tmp;
        
        if (buffer_valid) {
            lit_len_tmp = lenOffsetBuffer.range(63, 32);
            match_len_tmp = lenOffsetBuffer.range(15, 0);
            match_off_tmp = lenOffsetBuffer.range(31, 16);
        }

        // 优化：重构状态机，减少关键路径
        switch (next_state) {
            case WRITE_TOKEN: {
                if (buffer_valid) {
                    lit_length = lit_len_tmp;
                    match_length = match_len_tmp;
                    match_offset = match_off_tmp;
                    
                    // 优化：简化 inIdx 更新逻辑
                    uint32_t idx_increment = (match_length == 777 && match_offset == 777) ? 
                                           lit_length : (lit_length + match_length + 4);
                    inIdx += idx_increment;

                    // 优化：合并条件判断
                    bool is_special_end = (match_length == 777) && (match_offset == 777);
                    bool is_normal_end = (match_offset == 0) && (match_length == 0);
                    
                    if (is_special_end) {
                        inIdx = input_size;
                        lit_ending = true;
                    }

                    lit_len = lit_length;
                    write_lit_length = lit_length;
                    lit_ending = lit_ending || is_normal_end;
                    
                    // 优化：使用位操作优化条件逻辑
                    bool lit_len_ge_15 = (lit_length >= 15);
                    bool lit_len_gt_0 = (lit_length > 0);
                    
                    outValue.range(7, 4) = lit_len_ge_15 ? (ap_uint<4>)15 : 
                                           lit_len_gt_0 ? (ap_uint<4>)lit_length : (ap_uint<4>)0;
                    
                    // 优化：预计算 offset+1
                    match_offset_plus_one = match_offset + 1;
                    
                    bool match_len_ge_15 = (match_length >= 15);
                    outValue.range(3, 0) = match_len_ge_15 ? (ap_uint<4>)15 : (ap_uint<4>)match_length;
                    
                    if (lit_len_ge_15) {
                        lit_length -= 15;
                        next_state = WRITE_LIT_LEN;
                    } else if (lit_len_gt_0) {
                        lit_length = 0;
                        next_state = WRITE_LITERAL;
                    } else {
                        next_state = WRITE_OFFSET0;
                    }
                    
                    if (match_len_ge_15) {
                        match_length -= 15;
                        extra_match_len = true;
                    } else {
                        match_length = 0;
                        extra_match_len = false;
                    }
                    
                    write_output = true;
                    read_next_offset = false;
                    buffer_valid = false; // 当前缓冲区已处理
                }
                break;
            }
            
            case WRITE_LIT_LEN: {
                bool lit_len_ge_255 = (lit_length >= 255);
                outValue = lit_len_ge_255 ? (ap_uint<8>)255 : (ap_uint<8>)lit_length;
                
                if (lit_len_ge_255) {
                    lit_length -= 255;
                } else {
                    next_state = WRITE_LITERAL;
                }
                
                write_output = true;
                read_next_offset = false;
                break;
            }
            
            case WRITE_LITERAL: {
                if (!in_lit_inStream.empty()) {
                    outValue = in_lit_inStream.read();
                    write_lit_length--;
                    
                    if (write_lit_length == 0) {
                        next_state = lit_ending ? WRITE_TOKEN : WRITE_OFFSET0;
                        read_next_offset = lit_ending;
                    }
                    
                    write_output = true;
                }
                break;
            }
            
            case WRITE_OFFSET0: {
                outValue = match_offset_plus_one.range(7, 0);
                next_state = WRITE_OFFSET1;
                write_output = true;
                read_next_offset = false;
                break;
            }
            
            case WRITE_OFFSET1: {
                outValue = match_offset_plus_one.range(15, 8);
                next_state = extra_match_len ? WRITE_MATCH_LEN : WRITE_TOKEN;
                write_output = true;
                read_next_offset = !extra_match_len;
                break;
            }
            
            case WRITE_MATCH_LEN: {
                bool match_len_ge_255 = (match_length >= 255);
                outValue = match_len_ge_255 ? (ap_uint<8>)255 : (ap_uint<8>)match_length;
                
                if (match_len_ge_255) {
                    match_length -= 255;
                } else {
                    next_state = WRITE_TOKEN;
                    read_next_offset = true;
                }
                
                write_output = true;
                break;
            }
        }
        
        // 优化：异步读取下一个lenOffset值
        if (read_next_offset && !in_lenOffset_Stream.empty() && !buffer_valid) {
            lenOffsetBuffer = in_lenOffset_Stream.read();
            buffer_valid = true;
            hasBuffer = true;
        } else if (read_next_offset && buffer_valid) {
            // 缓冲区已有数据，直接标记为有效
            buffer_valid = true;
        }
        
        // 优化：简化写入逻辑
        if (write_output && compressedSize < input_size) {
            outStream << outValue;
            endOfStream << 0;
            compressedSize++;
        }
        
        // 优化：终止条件检查
        if (inIdx >= input_size && next_state == WRITE_TOKEN && !buffer_valid) {
            hasBuffer = false;
        }
    }

    // 优化：确保写入结束标记
    compressdSizeStream << compressedSize;
    outStream << 0;
    endOfStream << 1;
    
    // 添加性能监控
    #ifdef DEBUG
    std::cout << "lz4CompressPart2: compressed " << input_size << " to " << compressedSize << " bytes" << std::endl;
    #endif
}
```
### 人工审核与采纳情况
<!-- 采纳情况说明 -->
人工审核后发现其状态机化简存在状态丢失的现象；并且part1输出的数据流可能在part2状态机内读空，造成状态机死锁（DEADLOCK）的报错情况，后经多次尝试化简状态机失败，最终不予采纳。

---

## 使用场景 3

### 主要用途
<!-- 如有多次使用，可复制上述模板继续填写 -->
重构代码
### 完整 Prompt 内容
```
用循环展开优化上面的lz算子头文件（lz_compress.hpp），使其latency减小
```

### 模型输出摘要
<!-- 主要结论 -->
要对这个LZ压缩模块进行循环展开优化，需要重点优化内部的关键循环。
如：
```  
  #pragma HLS UNROLL FACTOR = 4  // 增加展开因子从2到4
  #pragma HLS expression_balance off  // [修改: 添加表达式平衡优化]
  #pragma HLS UNROLL  // [修改：完全展开匹配搜索]
```
### 人工审核与采纳情况
<!-- 采纳情况说明 -->
经过验证，我们发现利用循环展开提高其循环的并行度的确可行，并且能够显著降低其latency。检查后予以采纳。

---

## 使用场景 3

### 主要用途
<!-- 如有多次使用，可复制上述模板继续填写 -->
报告撰写
### 完整 Prompt 内容
```
阅读以下的xml格式报告，生成优化前后的资源对比情况
```

### 模型输出摘要
<!-- 主要结论 -->
资源前后对比如图
```  
+-----------------+---------+-----+--------+-------+-----+
|       Name      | BRAM_18K| DSP |   FF   |  LUT  | URAM|
+-----------------+---------+-----+--------+-------+-----+
|DSP              |        -|    -|       -|      -|    -|
|Expression       |        -|    -|       0|      6|    -|
|FIFO             |        2|    -|     361|    235|    -|
|Instance         |        -|    -|     566|   1749|    -|
|Memory           |        -|    -|       -|      -|    -|
|Multiplexer      |        -|    -|       -|      -|    -|
|Register         |        -|    -|       -|      -|    -|
+-----------------+---------+-----+--------+-------+-----+
|Total            |        2|    0|     927|   1990|    0|
+-----------------+---------+-----+--------+-------+-----+
|Available        |      280|  220|  106400|  53200|    0|
+-----------------+---------+-----+--------+-------+-----+
|Utilization (%)  |       ~0|    0|      ~0|      3|    0|
+-----------------+---------+-----+--------+-------+-----+
```
### 人工审核与采纳情况
<!-- 采纳情况说明 -->
经过验证，我们发现其阅读的报告内容准确无误，予以采纳。

---

## 总结

### 整体贡献度评估
<!-- 例如：
- 大模型在本项目中的总体贡献占比：约 X%
- 主要帮助领域：代码优化 / 文档撰写 / 调试分析
- 人工介入与修正比例：约 Y%
-->
- 大模型在本项目中的总体贡献占比：约 50%
- 主要帮助领域：代码优化 / 文档撰写 / 调试分析
- 人工介入与修正比例：约 50%
### 学习收获
<!-- 通过与大模型交互，您学到了哪些新知识或优化技巧？ -->
掌握了更准确更专业的prompt输出，在大模型的帮助下了解HLS语言的工作原理，借助LLM降低FPGA开发的门槛。

---
