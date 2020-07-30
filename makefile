include makefile.inc

NOW = $(shell date +"%Y-%m-%d(%H:%M:%S %z)")

# build destination directories
OBJDIR = ./output/$(MACHINE)
PKGDIR = ./output/$(MACHINE)/pkg/

# TARGETS
TARGET_SO = $(OBJDIR)/$(TARGET)-$(VERSION).so
TARGET_A = $(OBJDIR)/$(TARGET)-$(VERSION).a

# directories
# source directories
SRCDIR = ./src
INCDIR_PUB = ./include
INCDIR_PRIV = ./include_priv
INCDIRS = $(INCDIR_PUB) $(INCDIR_PRIV) $(if $(STAGINGDIR), $(STAGINGDIR)/include)
LIBDIR = $(if $(STAGINGDIR), -L$(STAGINGDIR)/lib)

# files
HEADERS = $(wildcard $(INCDIR_PUB)/$(TARGET_NAME)/*.h)
SOURCES = $(wildcard $(SRCDIR)/*.c)
VARIANTS = $(wildcard $(SRCDIR)/variants/*.c)
OBJECTS = $(addprefix $(OBJDIR)/,$(notdir $(SOURCES:.c=.o)))
OBJECTS += $(addprefix $(OBJDIR)/,$(notdir $(VARIANTS:.c=.o)))
OBJECTS += $(OBJDIR)/lex.amxp_expr.o \
           $(OBJDIR)/amxp_expr.tab.o \

# compilation and linking flags
CFLAGS += -Werror -Wall -Wextra \
          -Wformat=2 -Wno-unused-parameter -Wshadow \
          -Wwrite-strings -Wstrict-prototypes -Wold-style-definition \
          -Wredundant-decls -Wnested-externs -Wmissing-include-dirs \
		  -Wpedantic -Wno-format-nonliteral \
          -fPIC --std=gnu11 -g3 -Wmissing-declarations  \
		  $(addprefix -I ,$(INCDIRS)) -I$(OBJDIR) \
		  -pthread
LDFLAGS += $(LIBDIR) -pthread -shared -fPIC -Wl,--version-script=libamxp.version -lamxc -lpthread

# helper functions - used in multiple targets
define install_to
	$(INSTALL) -d $(1)$(PREFIX)$(INSTALL_LIB_DIR)
	$(INSTALL) -d $(1)$(PREFIX)$(INSTALL_INC_DIR)
	$(INSTALL) -d $(1)$(PREFIX)$(INSTALL_DOC_DIR)
	$(INSTALL) -m 0644 $(TARGET_SO) $(1)$(PREFIX)$(INSTALL_LIB_DIR)/$(TARGET)-$(VERSION).so
	$(INSTALL) -m 0644 $(TARGET_A) $(1)$(PREFIX)$(INSTALL_LIB_DIR)/$(TARGET)-$(VERSION).a
	$(INSTALL) -m 0644 $(HEADERS) $(1)$(PREFIX)$(INSTALL_INC_DIR)
endef

define create_changelog
	@$(ECHO) "Update changelog"
	mv CHANGELOG.md CHANGELOG.md.bak 
	head -n 9 CHANGELOG.md.bak > CHANGELOG.md
	$(ECHO) "" >> CHANGELOG.md 
	$(ECHO) "## Release $(VERSION) - $(NOW)" >> CHANGELOG.md  
	$(ECHO) "" >> CHANGELOG.md 
	$(GIT) log --pretty=format:"- %s" $$($(GIT) describe --tags | grep -v "merge" | cut -d'-' -f1)..HEAD  >> CHANGELOG.md
	$(ECHO) "" >> CHANGELOG.md 
	tail -n +10 CHANGELOG.md.bak >> CHANGELOG.md
	rm CHANGELOG.md.bak
endef

# targets
all: $(TARGET_SO) $(TARGET_A)

$(TARGET_SO): $(OBJECTS)
	$(CC) -Wl,-soname,$(TARGET)-$(VMAJOR).so -o $@ $(OBJECTS) $(LDFLAGS)

$(TARGET_A): $(OBJECTS)
	$(AR) rcs $(@) $^

-include $(OBJECTS:.o=.d)

$(OBJDIR)/lex.amxp_expr.o $(OBJDIR)/lex.amxp_expr.c: $(OBJDIR)/amxp_expr.tab.h src/amxp_expression.l | $(OBJDIR)/
	flex --header-file=$(OBJDIR)/amxp_expr_flex.h -o $(OBJDIR)/lex.amxp_expr.c src/amxp_expression.l
	$(CC) $(CFLAGS) -Wno-sign-compare -c -o $(OBJDIR)/lex.amxp_expr.o $(OBJDIR)/lex.amxp_expr.c

$(OBJDIR)/amxp_expr.tab.o $(OBJDIR)/amxp_expr.tab.c $(OBJDIR)/amxp_expr.tab.h: src/amxp_expression.y | $(OBJDIR)/
	bison -d --verbose -o $(OBJDIR)/amxp_expr.tab.c src/amxp_expression.y
	$(CC) $(CFLAGS) -c -o $(OBJDIR)/amxp_expr.tab.o $(OBJDIR)/amxp_expr.tab.c

$(OBJDIR)/%.o: $(SRCDIR)/%.c $(OBJDIR)/amxp_expr.tab.h | $(OBJDIR)/
	$(CC) $(CFLAGS) -c -o $@ $<
	@$(CC) $(CFLAGS) -MM -MP -MT '$(@) $(@:.o=.d)' -MF $(@:.o=.d) $(<)

$(OBJDIR)/:
	$(MKDIR) -p $@

changelog:
	$(call create_changelog) 

package: $(TARGET_SO) $(TARGET_A) $(HEADERS)
	$(call install_to,$(PKGDIR)) 
	cd $(PKGDIR) && $(TAR) -czvf ../$(TARGET)-$(VERSION).tar.gz .
	cp $(PKGDIR)../$(TARGET)-$(VERSION).tar.gz .
	make -C packages

install: $(TARGET_SO) $(TARGET_A) $(HEADERS)
	$(call install_to,$(DEST)) 
	cd $(DEST)$(PREFIX)$(INSTALL_LIB_DIR) && ln -fs $(TARGET)-$(VERSION).so $(TARGET).so
	cd $(DEST)$(PREFIX)$(INSTALL_LIB_DIR) && ln -fs $(TARGET)-$(VERSION).so $(TARGET)-$(VMAJOR).so

test: 
	make -C tests
	make -C tests coverage

doc: libamxp.doxy
	VERSION=$(VERSION) doxygen $<

clean:
	rm -rf ./output/ $(TARGET)-*.* $(TARGET)_*.*
	find . -name "run_test" -delete

.PHONY: clean test doc package
