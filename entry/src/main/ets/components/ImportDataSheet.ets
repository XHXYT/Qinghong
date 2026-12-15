import { QhState } from '../entryability/AppState'
import { dataBackupVM, ViaImportSection } from '../viewmodel/DataBackupViewModel'
import { ResourceUtils } from '../common/utils/app/ResourceUtil'

@ComponentV2
struct CheckRow {
  @Require @Param label: ResourceStr
  @Param checked: boolean = false
  @Event onToggle: (v: boolean) => void = () => {
  }

  build() {
    Row() {
      Text(this.label)
        .fontSize(16)
        .fontColor($r('sys.color.font_primary'))
        .layoutWeight(1)
      Checkbox()
        .size({ width: 24, height: 24 })
        .select(this.checked)
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height(48)
    .onClick(() => {
      this.onToggle(!this.checked)
    })
  }
}

/** 全局半模态内容：导入数据（Via 备份勾选数据段 / 导入进度） */
@ComponentV2
export struct ImportDataSheet {
  private sectionTitle(key: string): ResourceStr {
    if (key === 'favorites') {
      return $r('app.string.import_section_favorites')
    }
    if (key === 'filters') {
      return $r('app.string.ad_block_subscription')
    }
    if (key === 'home') {
      return $r('app.string.import_section_home')
    }
    if (key === 'scripts') {
      return $r('app.string.user_scripts')
    }
    if (key === 'tabs') {
      return $r('app.string.import_section_tabs')
    }
    if (key === 'history') {
      return $r('app.string.history')
    }
    return $r('app.string.bookmarks')
  }

  private sectionLabel(s: ViaImportSection): ResourceStr {
    const title: ResourceStr = this.sectionTitle(s.key)
    if (s.count <= 0) {
      return title
    }
    const countText: string =
      ResourceUtils.getStringWithArgs($r('app.string.import_section_count'), [s.count])
    return ResourceUtils.getString(title) + countText
  }

  private progressText(): string {
    const step: string = dataBackupVM.importStep
    if (step === 'restore' || step === '') {
      return ResourceUtils.getString($r('app.string.importing_data'))
    }
    const title: string = ResourceUtils.getString(this.sectionTitle(step))
    return ResourceUtils.getStringWithArgs($r('app.string.importing_section'), [title])
  }

  build() {
    Column() {
      if (dataBackupVM.importScan !== null && dataBackupVM.importScan.kind === 'via'
        && !dataBackupVM.importBusy) {
        Text($r('app.string.import_via_detected'))
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .margin({ bottom: 8 })
        Column() {
          ForEach(dataBackupVM.importScan.sections, (s: ViaImportSection, index: number) => {
            CheckRow({
              label: this.sectionLabel(s),
              checked: dataBackupVM.importSel[index] === true,
              onToggle: (v: boolean): void => {
                dataBackupVM.importSel[index] = v
              }
            })
          }, (s: ViaImportSection, index: number): string => `${s.key}_${index}`)
        }
        .width('100%')
        .borderRadius(16)
        .backgroundColor($r('app.color.background_color'))
        .clip(true)
        .padding({ left: 12, right: 12 })

        Row({ space: 12 }) {
          Button($r('app.string.cancel'))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .layoutWeight(1)
            .height(44)
            .borderRadius(22)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .fontColor($r('sys.color.font_primary'))
            .onClick((): void => {
              dataBackupVM.cancelImportScan()
            })
          Button($r('app.string.import'))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .layoutWeight(1)
            .height(44)
            .borderRadius(22)
            .backgroundColor(QhState.currentThemeColor)
            .fontColor(Color.White)
            .onClick((): void => {
              dataBackupVM.confirmImportSelection()
            })
        }
        .width('100%')
        .margin({ top: 20 })
      } else {
        Column({ space: 14 }) {
          LoadingProgress()
            .width(42)
            .height(42)
            .color(QhState.currentThemeColor)
          Text(this.progressText())
            .fontSize(15)
            .fontColor($r('sys.color.font_primary'))
        }
        .width('100%')
        .padding({ top: 30, bottom: 38 })
      }
    }
    .width('100%')
    .padding({ left: 24, right: 24, bottom: 24 })
  }
}
