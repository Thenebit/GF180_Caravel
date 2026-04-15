BIN="caravel.sim"
GF_LIB="../gf180mcu_simple_cell_library"
SRC_DIR="../gf180mcu-testchip2025/caravel/verilog"
HDR_DIR="../gf180mcu-testchip2025/src"

iverilog -g 2012 -D SLOT_1X1 -D FUNCTIONAL\
         -I $SRC_DIR -I $HDR_DIR \
         -y $SRC_DIR -y $GF_LIB -c filelist.f \
         tb.v -o $BIN


if [ $? -ne 0 ]; then
    echo "Compilation failed"
    exit 1
fi

echo -e "Compilation sucessful\n\n"

./$BIN
rm $BIN

#gtkwave *.vcd &> /dev/null
rm *.vcd &> /dev/null
