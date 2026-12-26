/*

decrunch_extreme.asm

NMOS 6502 decompressor for TSCrunch 1.4 standalone streams.

This code is written for the KickAssembler assembler.

Copyright Antonio Savona 2022.

*/


//#define INPLACE 		//Enables inplace decrunching. Use -i switch when crunching.

.label tsget 	= $f8	//2 bytes
.label tstemp	= $fa
.label tsput 	= $fb	//2 bytes
.label lzput 	= $fd	//2 bytes


#if INPLACE

.macro TS_DECRUNCH(src)
{
		lda #<src
		sta.zp tsget
		lda #>src
		sta.zp tsget + 1
		jsr tsdecrunch
}

#else

.macro TS_DECRUNCH(src,dst)
{
		lda #<src
		sta.zp tsget
		lda #>src
		sta.zp tsget + 1
		lda #<dst
		sta.zp tsput
		lda #>dst
		sta.zp tsput + 1
		jsr tsdecrunch
}

#endif


tsdecrunch:
{
	decrunch:

	#if INPLACE
			ldy #$ff
		!:	iny
			lda (tsget),y
			sta tsput,y     // saved byte temporarily occupies lzput
			cpy #2          // destination and saved byte, no run header
			bne !-
			pha
			tya             // carry set, advance by 2 + 1
			ldy #0
			beq update_getonly
	#else
			ldy #0
			beq entry2
	#endif

	done:
	#if INPLACE
			pla
			sta (tsput),y
	#endif
			rts

	//LZ2
	lz2:
			beq done

			ora #$80
			adc tsput
			sta lzput
			lda tsput + 1
			sbc #$00
			sta lzput + 1

			//y already zero
			lda (lzput),y
			sta (tsput),y
			iny
			lda (lzput),y
			sta (tsput),y

			tya //y = a = 1.
			tax //y = a = x = 1. a + carry = 2
	#if INPLACE
			bne updatezp
	#else
			dey //ldy #0
			beq updatezp_noclc
	#endif

	entry2:
			lax (tsget),y

			bmi rleorlz

			cmp #$20
			bcs lz2

	//literal
	literal:

	#if INPLACE

			inc tsget
			beq updatelit_hi
		return_from_updatelit:
			and #1
			bne !odd+

		ts_delit_loop:

			lda (tsget),y
			sta (tsput),y
			iny
			dex
		!odd:
			lda (tsget),y
			sta (tsput),y
			iny
			dex

			bne ts_delit_loop

			tya
			tax
			//carry is clear
	updatezp:
			ldy #0
	#else	//not inplace
			tay

			and #1
			bne !odd+

		ts_delit_loop:

			lda (tsget),y
			dey
			sta (tsput),y
		!odd:
			lda (tsget),y
			dey
			sta (tsput),y

			bne ts_delit_loop

			txa
			inx
	#endif

	updatezp_noclc:
			adc tsput
			sta tsput
			bcs updateput_hi
		putnoof:
			txa
		update_getonly:
			adc tsget
			sta tsget
			bcc entry2
			inc tsget + 1
			bcs entry2

	#if INPLACE
	updatelit_hi:
			inc tsget+1
			bcc return_from_updatelit
	#endif

	#if !INPLACE
	literal128:
			txa             // LAX kept $80 in X, ALR cleared carry
			bmi literal
	#endif
	rleorlz:

			alr #$7f
			bcc ts_delz

		//RLE
			beq zeroRun

		plain:
			ldx #2
			iny
			sta tstemp		//number of bytes to de-rle

			lsr				//c = test parity

			lda (tsget),y	//fetch rle byte
			ldy tstemp
		runStart:
			sta (tsput),y

			bcs !odd+
			sec

		ts_derle_loop:
			dey
			sta (tsput),y
		!odd:

			dey
			sta (tsput),y

			bne ts_derle_loop

			//update zero page with a = runlen, x = 2 , y = 0
			lda tstemp
			bcs updatezp_noclc

	//LZ
	ts_delz:
			// Only $80 gives Z=1 and C=0 after ALR.
	#if INPLACE
			beq literal     // X=128, A=0 has the correct parity
	#else
			beq literal128
	#endif

			lsr
			sta lzto + 1

			iny

			lda tsput
			bcc long

			sbc (tsget),y
			sta lzput
			lda tsput+1

			sbc #$00

			ldx #2
			//lz MUST decrunch forward
	lz_put:
			sta lzput+1

			ldy #0

			lda lzto + 1
			lsr
			bcs !odd+

			lda (lzput),y
			sta (tsput),y
	ts_delz_loop:
			iny

	!odd:

			lda (lzput),y
			sta (tsput),y

			iny

			lda (lzput),y
			sta (tsput),y

	lzto:	cpy #0
			bne ts_delz_loop

			tya
#if INPLACE
			//update zero page with a = runlen, x = 2, y = 0
			//clc not needed as we have len - 1 in A (from the encoder) and C = 1
			bcs updatezp
#else
			//update zero page with a = runlen, x = 2, y = 0
			ldy #0
			//clc not needed as we have len - 1 in A (from the encoder) and C = 1
			bcs updatezp_noclc
#endif

	updateput_hi:
			inc tsput+1
			clc
			bcc putnoof

	// $81 leaves A=Y=0 and C=1. Patch four $40-strided absolute stores while
	// advancing tsput by 4 * $40 = $100 (carry occurs once, incrementing tsput+1).
	zeroRun:
			ldx #9
			lda tsput
			clc
		zr_setup:
			sta zr_st + 1,x
			tay
			lda tsput + 1
			sta zr_st + 2,x
			tya
			adc #$40
			bcc !+
			inc tsput + 1
			clc
		!:	dex
			dex
			dex
			bpl zr_setup
			lda #0
			ldy #$3f
		zr_loop:
		zr_st:
			.for (var i = 0; i < 4; i++) {
				sta $ffff,y
			}
			dey
			bpl zr_loop
			iny
			sec
			jmp update_getonly

	long:
			//carry is clear and compensated for from the encoder
			adc (tsget),y
			sta lzput
			iny
			lax (tsget),y
			ora #$80
			adc tsput + 1

			cpx #$80
			rol lzto + 1
			ldx #3

			bne lz_put

}
