#include "foreign.h"
#include "sys/sys.h"
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
static unsigned checks;
#define CHECK(test) do { checks++; if (!(test)) { fprintf(stderr,"FAIL foreign runtime at %d: %s\n",__LINE__,foreign_error(f)->message); return 1; } } while (0)
/* Fail only the selected runtime operation, after fixture setup. */
static long remaining = -1;
void *__real_calloc(size_t count, size_t size);
void *__real_realloc(void *pointer, size_t size);
void *__wrap_calloc(size_t count, size_t size) {
    if (remaining == 0) { errno = ENOMEM; return NULL; }
    if (remaining > 0) remaining--;
    return __real_calloc(count, size);
}
void *__wrap_realloc(void *pointer, size_t size) {
    if (remaining == 0) { errno = ENOMEM; return NULL; }
    if (remaining > 0) remaining--;
    return __real_realloc(pointer, size);
}
static ForeignId prepare(Foreign *f,ForeignId lib,const char *name,ForeignType result,ForeignType argument){ForeignId s=foreign_symbol(f,lib,name,strlen(name));return s?foreign_prepare(f,s,0,result,&argument,1):0;}
int main(int argc,char **argv){
    if(argc!=2)return 2;
    ForeignSystem system={sys_library_open,sys_library_symbol,sys_library_close,sys_library_error,sys_foreign_capture,sys_library_program};
    Foreign *f=foreign_create(&system);
    CHECK(f!=NULL);
    CHECK(foreign_live(f)==0);
    ForeignId lib=foreign_library(f,argv[1],strlen(argv[1]));
    CHECK(lib!=0);
    CHECK(foreign_library(f,"/nonexistent/runeffi",20)==0);
    CHECK(foreign_symbol(f,lib,"missing_symbol",14)==0);
    ForeignType kinds[]={FOREIGN_I8,FOREIGN_U8,FOREIGN_I16,FOREIGN_U16,FOREIGN_I32,FOREIGN_U32,FOREIGN_I64,FOREIGN_U64,FOREIGN_F32,FOREIGN_F64};
    const char *names[]={"rf_i8","rf_u8","rf_i16","rf_u16","rf_i32","rf_u32","rf_i64","rf_u64","rf_float","rf_double"};
    for(size_t i=0;i<sizeof kinds/sizeof kinds[0];i++){
        ForeignId call=prepare(f,lib,names[i],kinds[i],kinds[i]);
        CHECK(call!=0);
        ForeignValue argument={.type=kinds[i]},result={0};
        if(kinds[i]==FOREIGN_F32||kinds[i]==FOREIGN_F64)argument.value.real=0.25;
        else if(kinds[i]==FOREIGN_U64)argument.value.word=UINT64_MAX;
        else if(kinds[i]==FOREIGN_I64)argument.value.integer=INT64_MIN;
        else argument.value.integer=42;
        ForeignError captured;
        CHECK(foreign_call(f,call,&argument,1,&result,&captured)==0);
        if(kinds[i]==FOREIGN_F32||kinds[i]==FOREIGN_F64)CHECK(result.value.real==0.25);
        else if(kinds[i]==FOREIGN_U64)CHECK(result.value.word==UINT64_MAX);
        else if(kinds[i]==FOREIGN_I64)CHECK(result.value.integer==INT64_MIN);
        else CHECK(result.value.integer==42);
        if(kinds[i]==FOREIGN_I8){argument.value.integer=128;CHECK(foreign_call(f,call,&argument,1,&result,&captured)==-1);CHECK(foreign_error(f)->error_number==ERANGE);}
    }
    ForeignId memory=foreign_memory(f,6);
    CHECK(memory!=0);
    CHECK(foreign_write(f,memory,0,"owned",6)==0);
    ForeignId view=foreign_view(f,memory,1,3);
    CHECK(view!=0);
    CHECK(foreign_release(f,memory)==-1);
    char bytes[6]={0};
    CHECK(foreign_read(f,view,0,bytes,3)==0&&memcmp(bytes,"wne",3)==0);
    CHECK(foreign_read(f,view,2,bytes,2)==-1);
    ForeignId clone=prepare(f,lib,"rf_copy",FOREIGN_POINTER,FOREIGN_POINTER);
    CHECK(clone!=0);
    ForeignValue argument={.type=FOREIGN_POINTER,.value.pointer=memory},result;
    ForeignError captured;
    CHECK(foreign_call(f,clone,&argument,1,&result,&captured)==0&&result.value.pointer!=0);
    ForeignId owned=result.value.pointer;
    CHECK(foreign_read(f,owned,0,bytes,6)==0&&memcmp(bytes,"owned",6)==0);
    ForeignId release=prepare(f,lib,"rf_free",FOREIGN_VOID,FOREIGN_POINTER);
    CHECK(release!=0);
    argument.value.pointer=owned;
    CHECK(foreign_call(f,release,&argument,1,&result,&captured)==0);
    CHECK(foreign_release(f,owned)==0);
    CHECK(foreign_release(f,owned)==-1);
    CHECK(foreign_release(f,lib)==-1);
    CHECK(foreign_release(f,view)==0);
    CHECK(foreign_release(f,memory)==0);
    ForeignId fresh=foreign_memory(f,2);
    CHECK(fresh!=0&&fresh!=memory&&fresh!=owned);
    CHECK(foreign_read(f,memory,0,bytes,1)==-1);
    ForeignId error_call=prepare(f,lib,"rf_error",FOREIGN_I32,FOREIGN_I32);
    CHECK(error_call!=0);
    argument.type=FOREIGN_I32;argument.value.integer=ENOENT;
    CHECK(foreign_call(f,error_call,&argument,1,&result,&captured)==0&&result.value.integer==-1);
    CHECK(captured.error_number==ENOENT);
    Foreign *other=foreign_create(&system);
    CHECK(other!=NULL);
    CHECK(foreign_read(other,fresh,0,bytes,1)==-1);
    ForeignId other_memory=foreign_memory(other,2);
    CHECK(other_memory!=0&&other_memory!=fresh);
    foreign_destroy(other);
    size_t before=foreign_live(f);
    remaining=0;
    CHECK(foreign_memory(f,10)==0);
    remaining=-1;
    CHECK(foreign_live(f)==before);
    CHECK(foreign_error(f)->error_number==ENOMEM);
    /* Failure at each prepared-call allocation must leave no live entry. */
    ForeignId error_symbol=foreign_symbol(f,lib,"rf_error",8);
    CHECK(error_symbol!=0);
    ForeignId var_symbol=foreign_symbol(f,lib,"rf_variadic",11);
    CHECK(var_symbol!=0);
    ForeignType var_types[]={FOREIGN_U32,FOREIGN_I32,FOREIGN_I32,FOREIGN_I32};
    ForeignId var_call=foreign_prepare_variadic(f,var_symbol,0,FOREIGN_I32,var_types,4,1);
    CHECK(var_call!=0);
    ForeignValue var_values[]={{.type=FOREIGN_U32,.value.word=3},
        {.type=FOREIGN_I32,.value.integer=3},{.type=FOREIGN_I32,.value.integer=14},
        {.type=FOREIGN_I32,.value.integer=25}};
    CHECK(foreign_call(f,var_call,var_values,4,&result,&captured)==0 && result.value.integer==42);
    CHECK(foreign_release(f,var_call)==0);
    CHECK(foreign_prepare_variadic(f,var_symbol,0,FOREIGN_I32,var_types,4,0)==0);
    CHECK(foreign_prepare_variadic(f,var_symbol,0,FOREIGN_I32,var_types,4,5)==0);
    CHECK(foreign_prepare_variadic(f,var_symbol,1,FOREIGN_I32,var_types,4,1)==0);
    CHECK(foreign_prepare_variadic(f,var_symbol,0,FOREIGN_I32,NULL,4,1)==0);
    ForeignType unpromoted[]={FOREIGN_U32,FOREIGN_F32};
    CHECK(foreign_prepare_variadic(f,var_symbol,0,FOREIGN_I32,unpromoted,2,1)==0);
    unpromoted[1]=FOREIGN_I8;
    CHECK(foreign_prepare_variadic(f,var_symbol,0,FOREIGN_I32,unpromoted,2,1)==0);
    before=foreign_live(f);
    ForeignType i32=FOREIGN_I32;
    for(long step=0;step<3;step++){
        remaining=step;
        CHECK(foreign_prepare(f,error_symbol,0,FOREIGN_I32,&i32,1)==0);
        remaining=-1;
        CHECK(foreign_live(f)==before);
        remaining=step;
        CHECK(foreign_prepare_variadic(f,var_symbol,0,FOREIGN_I32,var_types,4,1)==0);
        remaining=-1;
        CHECK(foreign_live(f)==before);
    }
    remaining=0;
    CHECK(foreign_call(f,error_call,&argument,1,&result,&captured)==-1);
    remaining=-1;
    CHECK(foreign_live(f)==before);
    /* The program's own namespace (G02): the C library, not the subject,
       which sys_library_open opened with local scope. */
    ForeignId program=foreign_program(f);
    CHECK(program!=0);
    ForeignId abs_symbol=foreign_symbol(f,program,"abs",3);
    CHECK(abs_symbol!=0);
    CHECK(foreign_symbol(f,program,"rf_global",9)==0);
    ForeignId abs_call=foreign_prepare(f,abs_symbol,0,FOREIGN_I32,&i32,1);
    argument.type=FOREIGN_I32;argument.value.integer=-42;
    CHECK(abs_call!=0&&foreign_call(f,abs_call,&argument,1,&result,&captured)==0&&result.value.integer==42);
    CHECK(foreign_release(f,program)==-1);
    CHECK(foreign_release(f,abs_call)==0&&foreign_release(f,abs_symbol)==0);
    /* A lookup that succeeds leaves C's errno as it was, since errno may be
       what is looked up; one that fails has its own reason, not one before it. */
    errno=EXDEV;
    ForeignId again=foreign_program(f);
    CHECK(errno==EXDEV&&again!=0);
    abs_symbol=foreign_symbol(f,again,"abs",3);
    CHECK(errno==EXDEV&&abs_symbol!=0);
    CHECK(foreign_symbol(f,again,"rf_global",9)==0&&foreign_error(f)->error_number==ENOENT);
    errno=EXDEV;
    CHECK(foreign_release(f,abs_symbol)==0&&foreign_release(f,again)==0&&errno==EXDEV);
    ForeignId opened=foreign_library(f,argv[1],strlen(argv[1]));
    CHECK(errno==EXDEV&&opened!=0);
    CHECK(foreign_release(f,opened)==0&&foreign_release(f,program)==0);
    /* A C variable through its symbol (G06): storage of no known extent. */
    ForeignId global=foreign_symbol(f,lib,"rf_global",9);
    int32_t value=0;
    CHECK(global!=0&&foreign_read(f,global,0,&value,4)==0&&value==41);
    value=99;
    CHECK(foreign_write(f,global,0,&value,4)==0);
    ForeignId bump_symbol=foreign_symbol(f,lib,"rf_global_bump",14);
    ForeignId bump=bump_symbol?foreign_prepare(f,bump_symbol,0,FOREIGN_I32,NULL,0):0;
    CHECK(bump!=0&&foreign_call(f,bump,NULL,0,&result,&captured)==0&&result.value.integer==100);
    ForeignId global_view=foreign_view(f,global,0,4);
    CHECK(global_view!=0&&foreign_read(f,global_view,0,&value,4)==0&&value==100);
    CHECK(foreign_read(f,global_view,0,&value,8)==-1);
    CHECK(foreign_release(f,global)==-1);
    CHECK(foreign_release(f,global_view)==0&&foreign_release(f,global)==0);
    CHECK(foreign_release(f,bump)==0&&foreign_release(f,bump_symbol)==0);
    /* A text through its terminator: in units of one byte and of two, within
       the limit and the extent, and of a pointer with no byte read past it. */
    size_t length=0;
    ForeignId text=foreign_memory(f,7);
    CHECK(text!=0&&foreign_write(f,text,0,"a\0\0b\0\0c",7)==0);
    CHECK(foreign_terminated(f,text,0,7,1,&length)==0&&length==2);
    CHECK(foreign_terminated(f,text,2,7,1,&length)==0&&length==1);
    CHECK(foreign_terminated(f,text,0,7,2,&length)==0&&length==6);
    CHECK(foreign_terminated(f,text,1,7,2,&length)==0&&length==2);
    CHECK(foreign_terminated(f,text,0,1,1,&length)==1&&foreign_terminated(f,text,0,5,2,&length)==1);
    CHECK(foreign_terminated(f,text,6,9,1,&length)==1&&foreign_terminated(f,text,7,9,1,&length)==1);
    CHECK(foreign_terminated(f,text,8,9,1,&length)==-1&&foreign_error(f)->error_number==ERANGE);
    CHECK(foreign_terminated(f,text,0,7,3,&length)==-1&&foreign_error(f)->error_number==EINVAL);
    CHECK(foreign_release(f,text)==0&&foreign_terminated(f,text,0,7,1,&length)==-1);
    size_t page=(size_t)sysconf(_SC_PAGESIZE);
    char *pages=mmap(NULL,2*page,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
    CHECK(pages!=MAP_FAILED&&mprotect(pages+page,page,PROT_NONE)==0);
    memcpy(pages+page-6,"ab\0c\0",6);
    ForeignId edge=foreign_adopt(f,(uint64_t)(uintptr_t)(pages+page-6));
    CHECK(edge!=0&&foreign_terminated(f,edge,0,SIZE_MAX,1,&length)==0&&length==3);
    CHECK(foreign_terminated(f,edge,3,SIZE_MAX,1,&length)==0&&length==2);
    CHECK(foreign_terminated(f,edge,0,SIZE_MAX,2,&length)==0&&length==6);
    CHECK(foreign_release(f,edge)==0&&munmap(pages,2*page)==0);
    /* A function pointer native code returned is a function (G07), which the
       call prepared on it retains. */
    ForeignId negation_symbol=foreign_symbol(f,lib,"rf_negation",11);
    ForeignId negation=negation_symbol?foreign_prepare(f,negation_symbol,0,FOREIGN_POINTER,NULL,0):0;
    CHECK(negation!=0&&foreign_call(f,negation,NULL,0,&result,&captured)==0&&result.value.pointer!=0);
    ForeignId function=result.value.pointer;
    ForeignId negate=foreign_prepare(f,function,0,FOREIGN_I32,&i32,1);
    argument.value.integer=5;
    CHECK(negate!=0&&foreign_call(f,negate,&argument,1,&result,&captured)==0&&result.value.integer==-5);
    CHECK(foreign_release(f,function)==-1);
    CHECK(foreign_prepare(f,fresh,0,FOREIGN_I32,&i32,1)==0);
    CHECK(foreign_release(f,negate)==0&&foreign_release(f,function)==0);
    CHECK(foreign_release(f,negation)==0&&foreign_release(f,negation_symbol)==0);
    CHECK(foreign_live(f)==before);
    /* The address family (D29): a resource's address, a pointer resource of
       an address, and calls whose pointers are addresses, which lease and
       make no resource. */
    uint64_t at=0,elsewhere=0;
    CHECK(foreign_address(f,fresh,&at)==0&&at!=0);
    CHECK(foreign_address(f,memory,&elsewhere)==-1);
    CHECK(foreign_address(f,error_call,&elsewhere)==-1&&foreign_error(f)->error_number==EINVAL);
    ForeignId offset_symbol=foreign_symbol(f,lib,"rf_offset",9);
    ForeignType offset_types[2]={FOREIGN_POINTER,sizeof(size_t)==8?FOREIGN_U64:FOREIGN_U32};
    ForeignId offset=offset_symbol?foreign_prepare(f,offset_symbol,0,FOREIGN_POINTER,offset_types,2):0;
    ForeignValue offset_values[2];
    memset(offset_values,0,sizeof offset_values);
    offset_values[0].type=FOREIGN_POINTER;offset_values[0].value.word=at;
    offset_values[1].type=offset_types[1];offset_values[1].value.word=1;
    size_t live=foreign_live(f);
    CHECK(offset!=0&&foreign_call_addresses(f,offset,offset_values,2,&result,&captured)==0&&result.value.word==at+1);
    CHECK(foreign_live(f)==live);
    offset_values[0].value.word=0;
    CHECK(foreign_call_addresses(f,offset,offset_values,2,&result,&captured)==0&&result.value.word==1);
    /* an address is no identity */
    offset_values[0].value.word=at;
    CHECK(foreign_call(f,offset,offset_values,2,&result,&captured)==-1);
    ForeignId inside=foreign_adopt(f,at+1);
    CHECK(inside!=0&&foreign_release(f,fresh)==-1);
    CHECK(foreign_read(f,inside,0,bytes,1)==0&&foreign_read(f,inside,0,bytes,2)==-1);
    CHECK(foreign_address(f,inside,&elsewhere)==0&&elsewhere==at+1);
    CHECK(foreign_release(f,inside)==0);
    CHECK(foreign_adopt(f,0)==0&&foreign_error(f)->error_number==EINVAL);
    ForeignId abs_again=foreign_symbol(f,lib,"rf_i32",6);
    CHECK(abs_again!=0&&foreign_address(f,abs_again,&elsewhere)==0);
    ForeignId adopted=foreign_adopt(f,elsewhere);
    ForeignId echo=adopted?foreign_prepare(f,adopted,0,FOREIGN_I32,&i32,1):0;
    argument.type=FOREIGN_I32;argument.value.integer=-9;
    CHECK(echo!=0&&foreign_call_addresses(f,echo,&argument,1,&result,&captured)==0&&result.value.integer==-9);
    CHECK(foreign_release(f,adopted)==-1);
    CHECK(foreign_release(f,echo)==0&&foreign_release(f,adopted)==0&&foreign_release(f,abs_again)==0);
    CHECK(foreign_release(f,offset)==0&&foreign_release(f,offset_symbol)==0);
    CHECK(foreign_live(f)==before);
    /* An identity finds its own slot and no other, however many there are,
       when slots are used again, and after a growth that failed. */
    enum { MANY=300 };
    static ForeignId many[MANY];
    static unsigned char held[MANY];
    Foreign *registry=foreign_create(&system);
    CHECK(registry!=NULL&&!foreign_alive(registry,1));
    for(size_t i=0;i<MANY;i++){
        for(long step=0;(i==16||i==32)&&step<2;step++){
            remaining=step;
            CHECK(foreign_memory(registry,1)==0&&foreign_error(registry)->error_number==ENOMEM);
            remaining=-1;
        }
        held[i]=(unsigned char)(i*7);
        many[i]=foreign_memory(registry,1);
        CHECK(many[i]!=0&&foreign_write(registry,many[i],0,&held[i],1)==0);
    }
    for(size_t round=2;round<5;round++){
        for(size_t i=0;i<MANY;i+=round){
            ForeignId gone=many[i];
            CHECK(foreign_release(registry,gone)==0&&!foreign_alive(registry,gone));
            if(i%(2*round)==0)continue;
            many[i]=foreign_memory(registry,1);
            CHECK(many[i]!=0&&foreign_write(registry,many[i],0,&held[i],1)==0&&foreign_release(registry,gone)==-1);
        }
        for(size_t i=0;i<MANY;i+=2*round){
            many[i]=foreign_memory(registry,1);
            CHECK(many[i]!=0&&foreign_write(registry,many[i],0,&held[i],1)==0);
        }
        for(size_t i=0;i<MANY;i++)
            CHECK(foreign_alive(registry,many[i])&&foreign_read(registry,many[i],0,bytes,1)==0&&(unsigned char)bytes[0]==held[i]);
        CHECK(foreign_live(registry)==MANY);
    }
    CHECK(foreign_destroy(registry)==0);
    foreign_destroy(f);
    printf("PASS generic foreign runtime: %u checks\n",checks);
    return 0;
}
